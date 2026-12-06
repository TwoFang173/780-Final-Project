import Foundation
import Testing
@testable import STIResults

/// Header semantics also apply to saved summaries from earlier app versions; a
/// cached collection/report date must not become an unsupported testing-date claim.
struct ReportHeaderPresentationTests {
    @Test func parsedHeaderKeepsSourceNameAndPerformedDateWithItsResults() throws {
        let report = try #require(STITextParser().parse("""
        Patient name: Example, Alex DOB: 01/01/1990
        Collection date: 2026-12-06
        Test performed on: 2026-12-07
        Report date: 2026-12-08
        HIV Ag/Ab: Nonreactive
        """))
        #expect(report.header.patientName == "Example, Alex")
        #expect(report.header.testDate == "2026-12-07")
        #expect(report.header.supportingDate == nil)
        #expect(report.results == [STITestResult(testName: "HIV Ag/Ab", result: "Nonreactive")])
    }

    @Test(arguments: ["Collection date", "Report date"])
    func legacySavedDatesKeepTheirActualMeaning(_ label: String) throws {
        let report = STIReport(
            patientName: "Example, Alex", date: "2026-12-06", dateLabel: label,
            results: TestReports.negative.results
        )
        let decoded = try JSONDecoder().decode(
            SavedSTIReport.self, from: JSONEncoder().encode(SavedSTIReport(report: report))
        )
        #expect(decoded.isValid)
        #expect(decoded.report.header.patientName == "Example, Alex")
        #expect(decoded.report.header.testDate == "Not found in report")
        let prefix = label == "Collection date" ? "Specimen collected" : "Report issued"
        #expect(decoded.report.header.supportingDate == "\(prefix): 2026-12-06")
    }

    @Test(arguments: [nil, "", "DOB", "Date", "Unknown"] as [String?])
    func unclassifiedSavedDatesAreNotDisplayedAsWhenTestingOccurred(_ label: String?) {
        let report = STIReport(
            patientName: nil, date: "2026-12-06", dateLabel: label,
            results: TestReports.negative.results
        )
        #expect(report.header.testDate == "Not found in report")
        #expect(report.header.supportingDate == nil)
        #expect(report.header.patientName == "Name not found in report")
    }

    @Test func emptyMetadataIsExplicitAndDisplayProjectionDoesNotChangeJSONFields() throws {
        let report = STIReport(
            patientName: "  ", date: "\n", dateLabel: "Test date",
            results: TestReports.negative.results
        )
        #expect(report.header.patientName == "Name not found in report")
        #expect(report.header.testDate == "Not found in report")
        let data = try JSONEncoder().encode(report)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["patientName", "date", "dateLabel", "results"])
        #expect(object["header"] == nil)
    }

    @Test func savedDateLabelMatchingIgnoresCaseAndPreservesSourceDateSpelling() {
        let report = STIReport(
            patientName: "Álvarez, Zoë", date: "Dec 7, 2026", dateLabel: "tEsT dAtE",
            results: TestReports.negative.results
        )
        #expect(report.header.patientName == "Álvarez, Zoë")
        #expect(report.header.testDate == "Dec 7, 2026")
    }
}
