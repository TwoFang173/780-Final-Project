import Testing
@testable import STIResults

struct STITextParserBoundaryTests {
    @Test(arguments: [
        "Negative", "Positive", "Nonreactive", "Non-Reactive", "Reactive",
        "Not Detected", "Detected", "Equivocal", "Indeterminate", "Inconclusive",
        "Pending", "Invalid", "Not Performed", "Cancelled", "Canceled",
        "0.12 index", "<0.90", "≤ 0.90", "≥ 1.0", "1:2", "12 copies/ml"
    ])
    func supportedResultTokensRetainSourceSpelling(_ value: String) throws {
        let report = try #require(STITextParser().parse("HIV: \(value)"))
        #expect(report.results.map(\.result) == [value])
    }

    @Test(arguments: [
        "Negative (see note)", "Negative; MRN 12345", "0.9 - 1.1",
        "Not yet assessed by clinician", "DOB: 01/01/1990", ">= 1.0", ""
    ])
    func narrativeRangesAndExtraPersonalTextAreNotResults(_ value: String) {
        #expect(STITextParser().parse("HIV: \(value)") == nil)
    }

    @Test(arguments: [
        "2026-12-06", "12/6/2026", "12-6-2026", "Dec 6, 2026",
        "December 6, 2026", "Dec 6 2026", "December 6 2026"
    ])
    func supportedDatesAreValidatedWithoutReformatting(_ date: String) throws {
        let report = try #require(STITextParser().parse("Collected: \(date)\nRPR: Nonreactive"))
        #expect(report.date == date)
        #expect(report.dateLabel == "Collection date")
    }

    @Test(arguments: ["02/30/2026", "2026-13-01", "2026-02-29", "not a date"])
    func invalidDateDoesNotReplaceAnActualTestValue(_ date: String) throws {
        let report = try #require(STITextParser().parse("Collected: \(date)\nRPR: Nonreactive"))
        #expect(report.date == nil)
        #expect(report.dateLabel == nil)
        #expect(report.results.first?.result == "Nonreactive")
    }

    @Test func datePriorityDoesNotDependOnReportLineOrder() throws {
        for lines in [
            ["Reported: 12/08/2026", "Test date: 12/07/2026", "Collected: 12/06/2026"],
            ["Collected: 12/06/2026", "Test date: 12/07/2026", "Reported: 12/08/2026"]
        ] {
            let report = try #require(STITextParser().parse((lines + ["RPR: Nonreactive"]).joined(separator: "\n")))
            #expect(report.date == "12/07/2026")
            #expect(report.dateLabel == "Test date")
        }
        let testDate = try #require(STITextParser().parse("Reported: 12/08/2026\nTest date: 12/07/2026\nRPR: Nonreactive"))
        #expect(testDate.date == "12/07/2026")
        #expect(testDate.dateLabel == "Test date")
    }

    @Test(arguments: [
        "Test date", "Date tested", "Tested on", "Test performed",
        "Tests performed", "Test performed on", "Tests performed date"
    ])
    func explicitPerformedDateLabelsTakePriorityRegardlessOfCase(_ label: String) throws {
        for spelling in [label, label.uppercased(), label.lowercased()] {
            let report = try #require(STITextParser().parse("""
            Collected: 12/06/2026
            Reported: 12/08/2026
            \(spelling): 12/07/2026
            RPR: Nonreactive
            """))
            #expect(report.date == "12/07/2026")
            #expect(report.dateLabel == "Test date")
        }
    }

    @Test func collectionDateRemainsLabeledWhenPerformedDateIsMissing() throws {
        let report = try #require(STITextParser().parse("""
        Collected: 12/06/2026
        Reported: 12/08/2026
        RPR: Nonreactive
        """))
        #expect(report.date == "12/06/2026")
        #expect(report.dateLabel == "Collection date")
        #expect(report.header.testDate == "Not found in report")
        #expect(report.header.supportingDate == "Specimen collected: 12/06/2026")
    }

    @Test func conflictingPerformedDatesCannotBeResolvedUsingCollectionDate() {
        #expect(STITextParser().parse("""
        Collected: 12/06/2026
        Test date: 12/07/2026
        Test performed on: 12/08/2026
        RPR: Nonreactive
        """) == nil)
    }

    @Test func unicodeNamesAndPDFNonbreakingSpacesKeepOnlyAllowedFields() throws {
        let report = try #require(STITextParser().parse("""
        Patient name: Álvarez, Zoë  DOB: 01/01/1990
        Collection date: 2026-12-06  MRN: 123456
        HIV\u{00A0}Ag/Ab:\u{00A0}Nonreactive
        """))
        #expect(report.patientName == "Álvarez, Zoë")
        #expect(report.date == "2026-12-06")
        #expect(report.results.first?.testName == "HIV Ag/Ab")
    }

    @Test(arguments: [100, 101])
    func oversizedPanelsAreRejectedRatherThanPartiallyTruncated(_ count: Int) {
        let rows = (0..<count).map { "HIV assay \($0): Nonreactive" }.joined(separator: "\n")
        let report = STITextParser().parse(rows)
        if count == 100 {
            #expect(report?.results.count == count)
        } else {
            #expect(report == nil)
        }
    }
}
