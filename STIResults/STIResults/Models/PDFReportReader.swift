import Foundation
import CoreGraphics
import PDFKit
#if canImport(UIKit)
import UIKit
#else
// The optional Mac demo validator compiles this same reader with AppKit. The iOS
// target still uses UIKit; no desktop framework is linked into the application.
import AppKit
#endif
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
        var previousTable: PDFTableLayout?
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            // PDFKit/UIKit create temporary page images. Foundation's autoreleasepool
            // releases eligible intermediates between pages to reduce peak memory use.
            let text: String = try autoreleasepool {
                guard let page = document.page(at: index) else { throw ResultsError.unreadableDocument }
                let embedded = page.string ?? ""
                // PDF streams may append field values after the rest of the page.
                // PDFKit word selections recover their visual positions without OCR.
                var positionedTable = previousTable?.canContinue == true ? previousTable : nil
                let positioned = try positionedText(on: page, text: embedded, table: &positionedTable)
                if STITextParser().parse(positioned) != nil {
                    previousTable = positionedTable
                    return positioned
                }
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
                #if canImport(UIKit)
                let bitmap = image.cgImage
                #else
                let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
                #endif
                guard let cgImage = bitmap else { throw ResultsError.unreadableDocument }
                var recognizedTable = previousTable?.canContinue == true ? previousTable : nil
                let recognized = try recognizeText(in: cgImage, table: &recognizedTable)
                previousTable = recognizedTable
                return recognized.isEmpty ? embedded : recognized
            }
            pages.append(text)
        }
        // Keep page boundaries as line breaks so adjacent page text is not fused into
        // a single test/value token. The parser checks conflicts across the full report.
        return pages.joined(separator: "\n")
    }

    /// PDFSelection maps UTF-16 word ranges to page rectangles, allowing the shared
    /// layout helper to restore table cells and side-by-side form fields. Rotated
    /// pages retain the existing raw-text/OCR fallback instead of guessing orientation.
    private func positionedText(on page: PDFPage, text: String, table: inout PDFTableLayout?) throws -> String {
        let bounds = page.bounds(for: .mediaBox)
        // Bound the additional per-word PDFSelection work on unusually dense pages.
        // Larger text layers retain the established raw-text/OCR fallback.
        guard page.rotation == 0, bounds.width > 0, bounds.height > 0,
              text.utf16.count <= 100_000 else { return "" }
        let expression = try NSRegularExpression(pattern: #"\S+"#)
        let matches = expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
        let fragments = try matches.compactMap { match -> PDFTextFragment? in
            try Task.checkCancellation()
            guard let range = Range(match.range, in: text),
                  let selection = page.selection(for: match.range) else { return nil }
            let box = selection.bounds(for: page)
            guard !box.isEmpty, !box.isInfinite, !box.isNull else { return nil }
            return PDFTextFragment(text: String(text[range]), box: CGRect(
                x: (box.minX - bounds.minX) / bounds.width,
                y: (box.minY - bounds.minY) / bounds.height,
                width: box.width / bounds.width, height: box.height / bounds.height
            ))
        }
        return PDFTextLayout.reconstruct(fragments, continuing: &table)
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

    private func recognizeText(in image: CGImage, table: inout PDFTableLayout?) throws -> String {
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
        var fragments: [PDFTextFragment] = []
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
                fragments.append(contentsOf: words.map { PDFTextFragment(text: $0.text, box: $0.box) })
            } else {
                // If some word boxes are unavailable, retain the whole observation.
                // Using only a partial word list could remove a real table cell.
                fragments.append(PDFTextFragment(text: recognizedText, box: observation.boundingBox))
            }
        }
        return PDFTextLayout.reconstruct(fragments, continuing: &table)
    }
}
