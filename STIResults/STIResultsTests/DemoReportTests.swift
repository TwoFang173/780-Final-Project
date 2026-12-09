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

    @Test(arguments: ["fictional_sti_report", "S236", "sample-report-std-panel", "STD-Test-Panel-Results"])
    func everySuppliedPDFMatchesItsReviewedExpectedReport(_ name: String) throws {
        let source = try fixture(name, extension: "pdf")
        let expectedName = name == "fictional_sti_report" ? "expected_results" : name + ".expected"
        let expectedURL = try fixture(expectedName, extension: "json")
        let expected = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: expectedURL))
        // Exercise the original PDF bytes with the real Apple reader, including the
        // second-page RPR, units, abbreviations, specimen differences, and blank dates.
        let report = try #require(STITextParser().parse(PDFReportReader().readText(from: source)))
        #expect(report == expected.report)
        #expect(report.header.collectionDate == (expected.report.date ?? "Not found in report"))
        let json = try #require(String(data: JSONEncoder().encode(SavedSTIReport(report: report)), encoding: .utf8))
        for excluded in ["08/15/1996", "01.01.1973", "AMH-261202-01", "380026", "DUMMYS236", "Ample Health", "CLIA"] {
            #expect(!json.contains(excluded))
        }
    }

    @Test(arguments: ["fictional_sti_report", "S236", "sample-report-std-panel", "STD-Test-Panel-Results"])
    func eachSampleSavesAndReloadsWithoutItsSourcePDF(_ name: String) async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let target = files.directory.appendingPathComponent("demo.pdf")
        try FileManager.default.copyItem(at: fixture(name, extension: "pdf"), to: target)
        let repository = ResultsRepository(documentsDirectory: files.documents)
        let outcome = try await repository.loadDefault()
        let report = try #require(outcome.report)
        let saved = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: files.savedURL))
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
