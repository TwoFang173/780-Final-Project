import CoreGraphics
import Foundation
import Testing
@testable import STIResults

struct PDFTextLayoutTests {
    private func word(_ text: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 0.1) -> PDFTextFragment {
        PDFTextFragment(text: text, box: CGRect(x: x, y: y, width: width, height: 0.012))
    }

    @Test func visualGeometryRestoresLateWrittenNameAndKeepsOtherPersonalFieldsSeparate() throws {
        // Simulate a form whose values were appended after the original table stream.
        // Only their positions, not their array order, should associate name/date.
        let fragments = [
            word("Patient:", 0.05, 0.90, 0.075),
            word("DOB: 08/15/1996", 0.40, 0.90, 0.20),
            word("Collected: 12/02/2026", 0.70, 0.90, 0.23),
            word("Tests - Rectal Swab", 0.05, 0.70, 0.25),
            word("Results", 0.45, 0.707), word("Reference Range", 0.75, 0.707, 0.20),
            word("Chlamydia trachomatis DNA", 0.05, 0.65, 0.30),
            word("Positive", 0.45, 0.657), word("Negative", 0.75, 0.657),
            word("John Doe", 0.15, 0.90)
        ]
        let report = try #require(STITextParser().parse(PDFTextLayout.reconstruct(fragments)))
        #expect(report.patientName == "John Doe")
        #expect(report.date == "12/02/2026")
        #expect(report.dateLabel == "Collection date")
        #expect(report.results == [STITestResult(testName: "Chlamydia trachomatis DNA [Rectal swab]", result: "Positive")])
    }

    @Test func blankResultStaysBlankWhenTheReferenceColumnHasAValue() {
        let fragments = [
            word("Test Name", 0.05, 0.70), word("Result", 0.45, 0.70),
            word("Reference Range", 0.75, 0.70, 0.20),
            word("HIV Ag/Ab", 0.05, 0.65), word("Nonreactive", 0.75, 0.65)
        ]
        #expect(STITextParser().parse(PDFTextLayout.reconstruct(fragments)) == nil)
    }

    @Test func barePatientIdentifierIsNotReclassifiedAsAName() throws {
        let fragments = [word("Patient: ABCDEF", 0.05, 0.90, 0.25), word("RPR: Nonreactive", 0.05, 0.70, 0.30)]
        let report = try #require(STITextParser().parse(PDFTextLayout.reconstruct(fragments)))
        #expect(report.patientName == nil)
        #expect(report.date == nil)
    }

    @Test func genericHeaderContinuesOntoAPageWithoutItsOwnHeader() throws {
        var table: PDFTableLayout?
        _ = PDFTextLayout.reconstruct([
            word("Test Name", 0.05, 0.8), word("Result", 0.45, 0.8),
            word("Reference Range", 0.75, 0.8, 0.2),
            word("HIV", 0.05, 0.7), word("Negative", 0.45, 0.7)
        ], continuing: &table)
        let second = PDFTextLayout.reconstruct([
            word("RPR", 0.05, 0.8), word("Reactive", 0.45, 0.8), word("Nonreactive", 0.75, 0.8)
        ], continuing: &table)
        let report = try #require(STITextParser().parse(second))
        #expect(report.results == [STITestResult(testName: "RPR", result: "Reactive")])
    }

    @Test func detachedColonAndTimestampStillYieldOnlyCollectionDate() throws {
        let text = PDFTextLayout.reconstruct([
            word("Collected", 0.05, 0.9), word(": 4/6/2021", 0.25, 0.9), word("11:18:00AM", 0.40, 0.9),
            word("RPR: Nonreactive", 0.05, 0.7, 0.30)
        ])
        let report = try #require(STITextParser().parse(text))
        #expect(report.date == "4/6/2021")
    }

    @Test func numericResultRetainsItsExplicitRatioUnitWithoutInterpretingReference() throws {
        let report = try #require(STITextParser().parse("""
        Test Name | Results | Units | Bio. Ref. Interval
        CHLAMYDIA TRACHOMATIS IgG ANTIBODY, SERUM (EIA) | 44.00 | RATIO | <0.8
        """))
        #expect(report.results.first?.result == "44.00 RATIO")
    }
}
