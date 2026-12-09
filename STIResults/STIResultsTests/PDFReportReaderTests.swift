import Foundation
import Testing
import UIKit
@testable import STIResults

// UIKit fixture drawing belongs on MainActor. These integration tests exercise real
// PDFKit/Vision output; repository tests separately isolate selection and persistence.
@MainActor
struct PDFReportReaderTests {
    @Test func extractsSelectablePDFText() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let url = files.directory.appendingPathComponent("selectable.pdf")
        try makePDF(scanned: false).write(to: url)
        let text = try PDFReportReader().readText(from: url)
        let report = try #require(STITextParser().parse(text))
        #expect(report.patientName == "Example, Alex")
        #expect(report.date == "2026-12-06")
        #expect(report.dateLabel == "Collection date")
        #expect(report.results.first?.result.lowercased() == "nonreactive")
    }

    @Test func recognizesImageOnlyPDFOnDevice() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let url = files.directory.appendingPathComponent("scanned.pdf")
        try makePDF(scanned: true).write(to: url)
        let text = try PDFReportReader().readText(from: url)
        let report = try #require(STITextParser().parse(text))
        #expect(report.patientName?.lowercased() == "example, alex")
        #expect(report.date == "2026-12-06")
        #expect(report.dateLabel == "Collection date")
        #expect(report.results.first?.result.lowercased() == "nonreactive")
    }

    @Test func generatedSummaryRenamedToPDFIsNotReadAsASource() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let report = try #require(STITextParser().parse("RPR: Nonreactive"))
        let url = files.directory.appendingPathComponent("renamed.pdf")
        try JSONEncoder().encode(SavedSTIReport(report: report)).write(to: url)
        #expect(try PDFReportReader().readText(from: url).isEmpty)
    }

    @Test func scannedTableKeepsResultsSeparateFromReferenceRanges() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let url = files.directory.appendingPathComponent("scanned-table.pdf")
        try makePDF(scanned: true, table: true).write(to: url)
        let text = try PDFReportReader().readText(from: url)
        let report = try #require(STITextParser().parse(text))
        #expect(report.results.first?.result.lowercased() == "reactive")
    }

    @Test func scannedBlankResultCannotAcquireTheReferenceValue() throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let url = files.directory.appendingPathComponent("blank-result.pdf")
        try makePDF(scanned: true, table: true, blankResult: true).write(to: url)
        let text = try PDFReportReader().readText(from: url)
        #expect(STITextParser().parse(text) == nil)
    }

    private func makePDF(scanned: Bool, table: Bool = false, blankResult: Bool = false) -> Data {
        // Draw all report content ourselves so fixtures contain no real patient data.
        // UIGraphicsPDFRenderer produces the PDF in memory; only the test's temporary
        // directory receives it, and ScanTestDirectory removes it after each test.
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let drawText = {
            if table {
                // Leave Flag blank and make Result differ from Reference Range.
                // This catches OCR reconstruction that drops a cell and shifts columns.
                let cells: [(String, CGPoint)] = [
                    ("Test Name", CGPoint(x: 40, y: 180)),
                    ("Result", CGPoint(x: 250, y: 180)),
                    ("Flag", CGPoint(x: 370, y: 180)),
                    ("Reference Range", CGPoint(x: 430, y: 180)),
                    ("HIV Ag/Ab", CGPoint(x: 40, y: 230)),
                    (blankResult ? "" : "Reactive", CGPoint(x: 250, y: 230)),
                    ("Nonreactive", CGPoint(x: 430, y: 230))
                ]
                for (text, point) in cells {
                    (text as NSString).draw(at: point, withAttributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.black])
                }
            } else {
                ("Patient name: Example, Alex\nCollected: 2026-12-06\nTest date: 2026-12-07\n\nHIV Ag/Ab: Nonreactive" as NSString).draw(
                    in: bounds.insetBy(dx: 40, dy: 80),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 26), .foregroundColor: UIColor.black]
                )
            }
        }
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            if scanned {
                // Rasterize the synthetic text first so PDFKit has no text layer to use.
                let image = UIGraphicsImageRenderer(bounds: bounds).image { imageContext in
                    UIColor.white.setFill()
                    imageContext.fill(bounds)
                    drawText()
                }
                image.draw(in: bounds)
            } else {
                drawText()
            }
        }
    }
}
