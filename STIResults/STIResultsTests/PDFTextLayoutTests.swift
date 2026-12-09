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
}
