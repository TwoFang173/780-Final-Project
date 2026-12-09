import Foundation
import Testing
@testable import STIResults

/// Collection is the only display date, including when old saved JSON contains
/// test/report dates. A legacy date is never relabeled as collection evidence.
struct ReportHeaderPresentationTests {
    @Test func headerUsesCollectionAndIgnoresAllOtherDates() throws {
        let report = try #require(STITextParser().parse("""
        Patient name: Example, Alex DOB: 01/01/1990
        Collection date: 2026-12-06
        Test performed on: 2026-12-07
        Received: 2026-12-08
        Completed: 2026-12-09
        Report date: 2026-12-10
        HIV Ag/Ab: Nonreactive
        """))
        #expect(report.header.patientName == "Example, Alex")
        #expect(report.header.collectionDate == "2026-12-06")
        #expect(report.dateLabel == "Collection date")
        #expect(report.results == [STITestResult(testName: "HIV Ag/Ab", result: "Nonreactive")])
    }

    @Test(arguments: ["Test date", "Report date", "Received", "Completed", "DOB", "Date", "Unknown", ""])
    func legacyNonCollectionDatesAreNotDisplayed(_ label: String) throws {
        let report = STIReport(patientName: "Example, Alex", date: "2026-12-06", dateLabel: label,
                               results: TestReports.negative.results)
        let decoded = try JSONDecoder().decode(SavedSTIReport.self, from: JSONEncoder().encode(SavedSTIReport(report: report)))
        #expect(decoded.isValid)
        #expect(decoded.report.header.collectionDate == "Not found in report")
    }

    @Test func missingOrBlankMetadataIsExplicitAndDoesNotAddJSONFields() throws {
        let report = STIReport(patientName: "  ", date: "", dateLabel: "Collection date", results: TestReports.negative.results)
        #expect(report.header.patientName == "Name not found in report")
        #expect(report.header.collectionDate == "Not found in report")
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
        #expect(Set(object.keys) == ["patientName", "date", "dateLabel", "results"])
    }

    @Test func collectionLabelMatchingIgnoresCaseAndKeepsSourceSpelling() {
        let report = STIReport(patientName: "Example, Alex", date: "Dec 7, 2026", dateLabel: "cOlLeCtIoN dAtE", results: TestReports.negative.results)
        #expect(report.header.collectionDate == "Dec 7, 2026")
    }
}
