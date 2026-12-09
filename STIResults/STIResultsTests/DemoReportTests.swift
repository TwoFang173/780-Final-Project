import Foundation
import Testing
@testable import STIResults

// An NSObject token resolves this test bundle instead of the app's main bundle.
// The fixture is a test-only resource; ordinary app builds contain no sample report.
private final class DemoFixtureBundleToken: NSObject {}

@MainActor
struct DemoReportTests {
    private func fixture(_ name: String, extension suffix: String) throws -> URL {
        try #require(Bundle(for: DemoFixtureBundleToken.self).url(forResource: name, withExtension: suffix))
    }

    @Test func suppliedFictionalPDFPreservesAllElevenSpecimenResultsAndMetadata() throws {
        let source = try fixture("fictional_sti_report", extension: "pdf")
        let expectedURL = try fixture("expected_results", extension: "json")
        let expected = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: expectedURL))
        // This exercises real PDFKit/Vision output, not text invented to fit the
        // parser. A negative reference must not replace the positive rectal result.
        let text = try PDFReportReader().readText(from: source)
        let report = try #require(STITextParser().parse(text))
        #expect(report == expected.report)
        #expect(report.results.count == 11)
        #expect(report.header.patientName == "John Doe")
        #expect(report.header.testDate == "Not found in report")
        #expect(report.header.supportingDate == "Specimen collected: 12/02/2026")
        let json = try #require(String(data: JSONEncoder().encode(SavedSTIReport(report: report)), encoding: .utf8))
        for excluded in ["08/15/1996", "AMH-261202-01", "Ample Health", "US BioTek", "CLIA"] {
            #expect(!json.contains(excluded))
        }
    }

    @Test func suppliedPDFIsSavedAndReloadedWithoutReadingTheSourceAgain() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let source = try fixture("fictional_sti_report", extension: "pdf")
        let target = files.directory.appendingPathComponent("demo.pdf")
        try FileManager.default.copyItem(at: source, to: target)
        let repository = ResultsRepository(documentsDirectory: files.documents)
        let outcome = try await repository.loadDefault()
        let report = try #require(outcome.report)
        #expect(report.results.count == 11)
        let saved = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: files.directory.appendingPathComponent(SavedSTIReport.fileName)))
        #expect(saved.isValid)
        #expect(saved.report == report)
        try FileManager.default.removeItem(at: target)
        let reloaded = try await repository.loadDefault()
        #expect(reloaded.report == report)
    }

    @Test func specimenSectionsKeepDifferencesButRejectConflictsWithinOneSpecimen() throws {
        let text = """
        Tests - Urine | Results | Reference Range
        Chlamydia trachomatis DNA | Negative | Negative
        Tests – Rectal Swab | Results | Reference Range
        Chlamydia trachomatis DNA | Positive | Negative
        """
        let report = try #require(STITextParser().parse(text))
        #expect(report.results.map(\.result) == ["Negative", "Positive"])
        #expect(report.results.map(\.testName) == ["Chlamydia trachomatis DNA [Urine]", "Chlamydia trachomatis DNA [Rectal swab]"])
        #expect(STITextParser().parse(text + "\nChlamydia trachomatis DNA | Negative | Negative") == nil)
    }

    @Test func unknownSpecimenAndBlankResultCannotAcquireAPreviousContextOrReference() {
        let text = """
        Tests - Urine | Results | Reference Range
        Chlamydia trachomatis DNA | | Negative
        Tests - Unknown | Results | Reference Range
        Chlamydia trachomatis DNA | Positive | Negative
        """
        #expect(STITextParser().parse(text) == nil)
    }

    @Test func specimenHeadersAndNumericHerpesAliasesIgnoreCase() throws {
        let report = try #require(STITextParser().parse("tEsTs - dBs\tReSuLtS\tReference Range\nHERPES 2 IgG (HSV 2)\tnEgAtIvE\tNegative"))
        #expect(report.results.first?.testName == "HERPES 2 IgG (HSV 2) [DBS]")
        #expect(report.results.first?.result == "nEgAtIvE")
        #expect(STITextParser().parse("Herpes 3 IgG: Negative") == nil)
    }
}
