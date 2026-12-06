import Foundation
import Testing
@testable import STIResults

/// Test the saved/exchanged contract rather than the particular JSON key ordering.
struct STIReportTests {
    @Test func savedReportRoundTripsWithOnlyDeclaredFields() throws {
        let source = SavedSTIReport(report: TestReports.negative)
        let data = try JSONEncoder().encode(source)
        let decoded = try JSONDecoder().decode(SavedSTIReport.self, from: data)
        #expect(decoded.isValid)
        #expect(decoded.report == source.report)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["format", "schemaVersion", "report"])
        let report = try #require(object["report"] as? [String: Any])
        #expect(Set(report.keys) == ["patientName", "date", "dateLabel", "results"])
        let results = try #require(report["results"] as? [[String: Any]])
        #expect(results.count == 1)
        let row = try #require(results.first)
        #expect(Set(row.keys) == ["testName", "result"])
    }

    @Test func missingMetadataRemainsMissingAcrossPersistence() throws {
        let report = STIReport(patientName: nil, date: nil, dateLabel: nil, results: TestReports.negative.results)
        let decoded = try JSONDecoder().decode(
            SavedSTIReport.self, from: JSONEncoder().encode(SavedSTIReport(report: report))
        )
        #expect(decoded.isValid)
        #expect(decoded.report.patientName == nil)
        #expect(decoded.report.date == nil)
        #expect(decoded.report.dateLabel == nil)
    }

    @Test(arguments: [0, 1, 100, 101])
    func reportCountBoundsRejectEmptyAndOversizedDisplays(_ count: Int) {
        let report = STIReport(
            patientName: nil, date: nil, dateLabel: nil,
            results: (0..<count).map { STITestResult(testName: "HIV assay \($0)", result: "Nonreactive") }
        )
        #expect(report.isValid == (1...100).contains(count))
    }

    @Test(arguments: [
        STITestResult(testName: "Glucose", result: "Negative"),
        STITestResult(testName: "HIV reference range", result: "Negative"),
        STITestResult(testName: "HIV", result: "Negative; MRN 12345"),
        STITestResult(testName: "HIV", result: ""),
        STITestResult(testName: "HIV " + String(repeating: "a", count: 180), result: "Negative")
    ])
    func editedUnsupportedRowsAreInvalid(_ result: STITestResult) {
        let report = STIReport(patientName: nil, date: nil, dateLabel: nil, results: [result])
        #expect(!report.isValid)
        #expect(!SavedSTIReport(report: report).isValid)
    }

    @Test(arguments: ["patientName", "date", "dateLabel"])
    func metadataLimitsApplyToEditedSavedReports(_ field: String) throws {
        var object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(SavedSTIReport(report: TestReports.negative))
        ) as? [String: Any])
        var report = try #require(object["report"] as? [String: Any])
        report[field] = String(repeating: "a", count: field == "patientName" ? 101 : 41)
        object["report"] = report
        let saved = try JSONDecoder().decode(
            SavedSTIReport.self, from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(!saved.isValid)
    }

    @Test func futureGeneratedVersionsAreRecognizedButCannotBeDisplayed() throws {
        var object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(SavedSTIReport(report: TestReports.negative))
        ) as? [String: Any])
        object["schemaVersion"] = 99
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(SavedSTIReport.recognizes(data)) // Must still be excluded as a PDF source.
        #expect(!(try JSONDecoder().decode(SavedSTIReport.self, from: data)).isValid)
        object["format"] = "another_app"
        let foreign = try JSONSerialization.data(withJSONObject: object)
        #expect(!SavedSTIReport.recognizes(foreign))
        #expect(!(try JSONDecoder().decode(SavedSTIReport.self, from: foreign)).isValid)
    }

    @Test(arguments: ["not JSON", "[]", "null", #"{"format":5}"#, #"{"report":{}}"#])
    func unrelatedContentsAreNotGeneratedDisplays(_ text: String) {
        #expect(!SavedSTIReport.recognizes(Data(text.utf8)))
    }

    @Test func rowIdentitySurvivesReloadAndDistinguishesChangedContent() throws {
        let row = STITestResult(testName: "HIV", result: "Nonreactive")
        let reloaded = try JSONDecoder().decode(STITestResult.self, from: JSONEncoder().encode(row))
        #expect(reloaded.id == row.id)
        #expect(STITestResult(testName: "HIV", result: "Reactive").id != row.id)
        #expect(STITestResult(testName: "RPR", result: "Nonreactive").id != row.id)
    }
}
