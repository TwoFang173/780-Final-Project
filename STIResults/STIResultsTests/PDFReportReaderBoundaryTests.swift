import Foundation
import PDFKit
import Testing
import UIKit
@testable import STIResults

/// UIKit creates entirely synthetic documents. Boundaries are tested with small
/// fixtures; the file-size check uses an injected cap rather than allocating 25 MB.
@MainActor
struct PDFReportReaderBoundaryTests {
    @Test func unreadableAndPasswordLockedPDFsAreRejected() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let invalid = try files.add("invalid.pdf", text: "Not a PDF", modified: 1)
        #expect(throws: ResultsError.unreadableDocument) { try PDFReportReader().readText(from: invalid) }

        let document = try #require(PDFDocument(data: makePDF(pages: 1)))
        // PDFKit's user/owner password options create a locked fixture; production
        // never asks for, stores, or guesses document passwords.
        let encrypted = try #require(document.dataRepresentation(options: [
            PDFDocumentWriteOption.ownerPasswordOption: "synthetic-owner",
            PDFDocumentWriteOption.userPasswordOption: "synthetic-reader"
        ]))
        let locked = files.directory.appendingPathComponent("locked.pdf")
        try encrypted.write(to: locked)
        let lockedDocument = try #require(PDFDocument(data: encrypted))
        try #require(lockedDocument.isLocked)
        #expect(throws: ResultsError.unreadableDocument) { try PDFReportReader().readText(from: locked) }
    }

    @Test(arguments: [40, 41])
    func pageLimitIsEnforcedBeforeOCR(_ pages: Int) throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let url = files.directory.appendingPathComponent("pages.pdf")
        try makePDF(pages: pages).write(to: url)
        if pages <= PDFReportReader.maximumPages {
            let text = try PDFReportReader().readText(from: url)
            let report = try #require(STITextParser().parse(text))
            #expect(report.results.count == 1) // Repeated pages must deduplicate.
        } else {
            #expect(throws: ResultsError.documentTooLarge) { try PDFReportReader().readText(from: url) }
        }
    }

    @Test func coordinatedReadAcceptsExactLimitAndRejectsOneByteOver() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let bytes = Data([1, 2, 3, 4])
        let url = files.directory.appendingPathComponent("small.pdf")
        try bytes.write(to: url)
        #expect(try PDFReportReader.readData(at: url, maximumBytes: 4) == bytes)
        #expect(throws: ResultsError.documentTooLarge) { try PDFReportReader.readData(at: url, maximumBytes: 3) }
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test func coordinatedReadRejectsDirectoriesAndSymbolicLinks() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        #expect(throws: ResultsError.unsafeLocation) {
            try PDFReportReader.readData(at: files.directory, maximumBytes: 100)
        }
        let source = try files.add("source.pdf", text: "Synthetic", modified: 1)
        let link = files.directory.appendingPathComponent("linked.pdf")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        #expect(throws: ResultsError.unsafeLocation) { try PDFReportReader.readData(at: link, maximumBytes: 100) }
    }

    @Test func cancelledPageWorkThrowsAndLeavesOriginalBytesUnchanged() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let bytes = makePDF(pages: 1)
        let url = files.directory.appendingPathComponent("source.pdf")
        try bytes.write(to: url)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try PDFReportReader().readText(from: url)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: url) == bytes)
    }

    private func makePDF(pages: Int) -> Data {
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for _ in 0..<pages {
                context.beginPage()
                ("RPR: Nonreactive" as NSString).draw(
                    at: CGPoint(x: 40, y: 80),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 26), .foregroundColor: UIColor.black]
                )
            }
        }
    }
}
