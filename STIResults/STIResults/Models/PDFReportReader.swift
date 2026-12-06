import Foundation
import CoreGraphics
import PDFKit
import UIKit
import Vision

/// Reads local PDFs only. PDFKit extracts embedded text; Vision handles scanned pages.
nonisolated struct PDFReportReader {
    // Bound accepted input size and page work so an unexpectedly large download
    // cannot start an unbounded OCR pass. These are prototype processing limits.
    static let maximumBytes = 25 * 1_024 * 1_024
    static let maximumPages = 40

    /// Takes one local snapshot, preferring usable embedded text before rendering OCR.
    /// Returned text is temporary input to the parser; this reader never saves it.
    func readText(from url: URL) throws -> String {
        let data = try Self.readData(at: url, maximumBytes: Self.maximumBytes)
        // Check contents as well as filenames: renaming our JSON to .pdf must not
        // make a previously generated summary look like a new laboratory source.
        if SavedSTIReport.recognizes(data) { return "" }
        guard let document = PDFDocument(data: data), !document.isLocked else {
            throw ResultsError.unreadableDocument
        }
        guard document.pageCount > 0, document.pageCount <= Self.maximumPages else {
            throw ResultsError.documentTooLarge
        }

        var pages: [String] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            // PDFKit/UIKit create temporary page images. Foundation's autoreleasepool
            // releases eligible intermediates between pages to reduce peak memory use.
            let text: String = try autoreleasepool {
                guard let page = document.page(at: index) else { throw ResultsError.unreadableDocument }
                let embedded = page.string ?? ""
                // One usable parsed result is the threshold for keeping this page's
                // embedded text, avoiding unnecessary OCR changes to usable text.
                // This does not prove that every visible row exists in the text layer.
                if STITextParser().parse(embedded) != nil { return embedded }

                // A PDF may contain a scanned table plus a selectable header. If its
                // embedded text has no clear result pair, also try OCR on that page.
                let bounds = page.bounds(for: .mediaBox)
                guard bounds.width > 0, bounds.height > 0 else { throw ResultsError.unreadableDocument }
                // Keep the aspect ratio and request a 2,400-point longest edge to
                // balance small-text recognition against per-page image allocation.
                let scale = 2_400 / max(bounds.width, bounds.height)
                let image = page.thumbnail(
                    of: CGSize(width: bounds.width * scale, height: bounds.height * scale),
                    for: .mediaBox
                )
                // PDFKit returns a UIKit image; expose its bitmap for Vision's local OCR.
                guard let cgImage = image.cgImage else { throw ResultsError.unreadableDocument }
                let recognized = try recognizeText(in: cgImage)
                return recognized.isEmpty ? embedded : recognized
            }
            pages.append(text)
        }
        // Keep page boundaries as line breaks so adjacent page text is not fused into
        // a single test/value token. The parser checks conflicts across the full report.
        return pages.joined(separator: "\n")
    }

    /// Files is allowed to edit these originals. Coordinate reads and take an in-memory
    /// snapshot so extraction does not race an external save; never make a disk copy.
    static func readData(at url: URL, maximumBytes: Int) throws -> Data {
        var outcome: Result<Data, Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            outcome = Result {
                let values = try coordinatedURL.resourceValues(
                    forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
                )
                guard values.isRegularFile == true, values.isSymbolicLink == false else {
                    throw ResultsError.unsafeLocation
                }
                guard let size = values.fileSize, size <= maximumBytes else {
                    throw ResultsError.documentTooLarge
                }
                // Check metadata before loading and actual bytes afterward: Files may
                // have changed the document since the first size value was obtained.
                let data = try Data(contentsOf: coordinatedURL)
                guard data.count <= maximumBytes else { throw ResultsError.documentTooLarge }
                return data
            }
        }
        // NSFileCoordinator reports coordination errors separately from errors inside
        // its accessor. Result carries the latter back out of the synchronous closure.
        if let coordinationError { throw coordinationError }
        guard let outcome else { throw ResultsError.unreadableDocument }
        return try outcome.get()
    }

    private func recognizeText(in image: CGImage) throws -> String {
        // Vision performs recognition on this bitmap. Select English explicitly
        // because the parser's labels/value vocabulary are currently English-only.
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        // Avoid language correction silently changing assay names, names, or values.
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])

        // Vision works on device. Keep only confident text, then reconstruct horizontal
        // rows so a table's Result and Reference Range cells remain separate columns.
        var fragments: [(text: String, box: CGRect)] = []
        let tokenPattern = try NSRegularExpression(pattern: #"\S+"#)
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.85 else { continue }
            let recognizedText = candidate.string
            // Word boxes retain large physical gaps even when OCR collapses the whole
            // table row into one string with single spaces. Preserve punctuation in tokens.
            let matches = tokenPattern.matches(in: recognizedText, range: NSRange(recognizedText.startIndex..., in: recognizedText))
            var words: [(text: String, box: CGRect)] = []
            for match in matches {
                // Foundation regex ranges use UTF-16 offsets; convert them to Swift
                // String ranges before asking Vision for that word's bounding box.
                guard let range = Range(match.range, in: recognizedText),
                      let rectangle = try? candidate.boundingBox(for: range) else { continue }
                words.append((String(recognizedText[range]), rectangle.boundingBox))
            }
            if !words.isEmpty, words.count == matches.count {
                fragments.append(contentsOf: words)
            } else {
                // If some word boxes are unavailable, retain the whole observation.
                // Using only a partial word list could remove a real table cell.
                fragments.append((recognizedText, observation.boundingBox))
            }
        }
        // Vision's normalized coordinates start at the lower left. Descending Y
        // reconstructs top-to-bottom rows; a height-relative tolerance groups words
        // on the same line despite small differences in recognized character boxes.
        fragments.sort { $0.box.midY > $1.box.midY }
        var rows: [[(text: String, box: CGRect)]] = []
        for fragment in fragments {
            if let last = rows.last, let anchor = last.first,
               abs(anchor.box.midY - fragment.box.midY) <= max(anchor.box.height, fragment.box.height) * 0.5 {
                rows[rows.count - 1].append(fragment)
            } else {
                rows.append([fragment])
            }
        }
        var columnAnchors: [CGFloat]?
        return rows.map { row in
            let ordered = row.sorted { $0.box.minX < $1.box.minX }
            var cells: [(text: String, box: CGRect)] = []
            var previous: CGRect?
            for fragment in ordered {
                if let lastBox = previous {
                    // Merge nearby words within a cell, but preserve larger gaps as
                    // column boundaries. This is a layout heuristic, not a guarantee
                    // that every laboratory's table can be reconstructed correctly.
                    let columnGap = fragment.box.minX - lastBox.maxX
                    if columnGap <= max(lastBox.height, fragment.box.height) * 1.2, !cells.isEmpty {
                        let index = cells.count - 1
                        cells[index].text += " " + fragment.text
                        cells[index].box = cells[index].box.union(fragment.box)
                        previous = fragment.box
                        continue
                    }
                }
                cells.append(fragment)
                previous = fragment.box
            }
            if STITextParser.resultColumns(in: cells.map(\.text)) != nil {
                columnAnchors = cells.map(\.box.minX)
            } else if let anchors = columnAnchors, let first = cells.first,
                      STITextParser.isTestName(first.text) {
                // Align to the actual header positions. A blank Flag cell is retained,
                // while a blank Result cell cannot pull the reference range into Result.
                var aligned = Array(repeating: "", count: anchors.count)
                for cell in cells {
                    guard let index = anchors.indices.min(by: {
                        abs(anchors[$0] - cell.box.minX) < abs(anchors[$1] - cell.box.minX)
                    }) else { continue }
                    let separator = aligned[index].isEmpty ? "" : " "
                    aligned[index] += separator + cell.text
                }
                return aligned.joined(separator: "\t")
            }
            return cells.map(\.text).joined(separator: "\t")
        }.joined(separator: "\n")
    }
}
