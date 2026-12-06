import Foundation
import Testing
@testable import STIResults

/// Synthetic text isolates association/filtering rules from PDFKit and OCR accuracy.
/// Swift Testing's parameterized cases cover many labels without duplicating test logic.
struct STITextParserTests {
    @Test(arguments: [
        "HPV", "Human papillomavirus DNA", "Human papilloma virus RNA",
        "HPV high risk mRNA E6/E7", "High-risk HPV DNA", "HR HPV",
        "HPV16", "HPV 16/18/45", "HPV-HR", "HPVHR",
        "Mycoplasma genitalium NAAT", "M. genitalium NAA", "M.genitalium PCR",
        "M genitalium", "Mgen",
        "HIV-1/2 Ag/Ab", "Chlamydia trachomatis", "Neisseria gonorrhoeae",
        "RPR", "VDRL", "Venereal Disease Research Laboratory", "TP-PA", "TPPA",
        "FTA-ABS", "Hepatitis B surface antigen", "HBV DNA", "HCV", "HSV-2 IgG",
        "Genital herpes", "Trichomonas vaginalis", "Trichomoniasis"
    ])
    func recognizedAssayNamesAndResultsAreCaseInsensitive(_ name: String) throws {
        for spelling in [name, name.lowercased(), name.uppercased()] {
            let report = try #require(STITextParser().parse("\(spelling): nOt DeTeCtEd"))
            // Matching ignores case, but the display retains the actual source text.
            #expect(report.results.first?.testName == spelling)
            #expect(report.results.first?.result == "nOt DeTeCtEd")
        }
    }

    @Test func mixedCaseHeadersAndFieldsAreRecognized() throws {
        let report = try #require(STITextParser().parse("""
        pAtIeNt NaMe: Example, Alex dOb: 01/01/1990
        cOlLeCtEd: 12/06/2026
        tEsT nAmE | rEsUlT | rEfErEnCe rAnGe
        hPv HiGh RiSk mRnA | pOsItIvE | Negative
        mYcOpLaSmA gEnItAlIuM | nOt DeTeCtEd | Not Detected
        """))
        #expect(report.patientName == "Example, Alex")
        #expect(report.date == "12/06/2026")
        #expect(report.results.map(\.result) == ["pOsItIvE", "nOt DeTeCtEd"])
    }

    @Test func differentlyCapitalizedDuplicatesDoNotConflict() throws {
        let report = try #require(STITextParser().parse("""
        HPV16: Negative
        hpv16: NEGATIVE
        mGEN: Not Detected
        Mgen: NOT DETECTED
        """))
        #expect(report.results.count == 2)
        #expect(report.results.first?.testName == "HPV16")
        #expect(report.results.first?.result == "Negative")
    }

    @Test func repeatedDateAndPatientSpellingCanDifferInCase() throws {
        let report = try #require(STITextParser().parse("""
        Patient name: Example, Alex
        PATIENT NAME: EXAMPLE, ALEX
        Collected: Dec 6, 2026
        COLLECTED: DEC 6, 2026
        Mgen: Not Detected
        """))
        #expect(report.patientName == "Example, Alex")
        #expect(report.date == "Dec 6, 2026")
    }

    @Test func genuinelyDifferentValuesStillConflictRegardlessOfCase() {
        #expect(STITextParser().parse("HPV16: negative\nhpv16: POSITIVE") == nil)
        #expect(STITextParser().parse("mgen: not detected\nMGEN: DETECTED") == nil)
    }

    @Test(arguments: [
        "HPV risk assessment", "High-risk HPV risk factors", "HPV vaccine",
        "HPV vaccination status", "HIV high risk", "MG", "Magnesium",
        "Mycoplasma hominis", "Mycoplasma species", "Ureaplasma urealyticum",
        "Pap smear", "Pap cytology", "HPV Reference Range"
    ])
    func unrelatedLabelsAndNarrativeAreNotAddedAsSTIResults(_ name: String) {
        #expect(STITextParser().parse("\(name): Negative") == nil)
    }

    @Test func extractsAllowedFieldsAndIgnoresReferenceRangeAndPII() throws {
        // Deliberately oppose the actual result and reference value, and place extra
        // personal fields nearby: the final JSON must preserve one and exclude the rest.
        let text = """
        Patient name: Example, Alex DOB: 01/01/1990
        MRN: 123456
        Address: 123 Synthetic Street
        Collection date: 12/06/2026
        Report date: 12/07/2026
        Test Name | Result | Reference Range
        HIV Ag/Ab, 4th Gen | Reactive | Nonreactive
        Chlamydia trachomatis, NAA | Negative | Negative
        """
        let report = try #require(STITextParser().parse(text))
        #expect(report.patientName == "Example, Alex")
        #expect(report.date == "12/06/2026")
        #expect(report.dateLabel == "Collection date")
        #expect(report.results.map(\.result) == ["Reactive", "Negative"])
        let saved = try JSONEncoder().encode(SavedSTIReport(report: report))
        let json = try #require(String(data: saved, encoding: .utf8))
        #expect(!json.contains("123456"))
        #expect(!json.contains("Synthetic Street"))
        #expect(!json.contains("01/01/1990"))
        let object = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        #expect(Set(object.keys) == Set(["format", "schemaVersion", "report"]))
    }

    @Test func supportsExplicitAndWrappedResults() throws {
        let report = try #require(STITextParser().parse("""
        HIV Ag/Ab
        Result: Nonreactive
        RPR: Non-Reactive
        Trichomonas vaginalis Result: Not Detected
        """))
        #expect(report.results.count == 3)
        #expect(report.results[2].result == "Not Detected")
    }

    @Test func referenceOnlyTextIsNotAResult() {
        // Negative fixtures are essential here: a plausible "Nonreactive" reference
        // must not turn an absent actual value into an apparently negative test.
        #expect(STITextParser().parse("""
        HIV Ag/Ab
        Reference range: Nonreactive
        """) == nil)
        #expect(STITextParser().parse("HIV Reference Range: Negative") == nil)
        #expect(STITextParser().parse("HIV counseling: Negative") == nil)
        #expect(STITextParser().parse("""
        Test Name | Result | Reference Range
        HIV Ag/Ab | | Nonreactive
        """) == nil)
        #expect(STITextParser().parse("""
        Test Name | Result | Reference Range
        HIV Ag/Ab
        Nonreactive
        """) == nil)
        #expect(STITextParser().parse("HIV Ag/Ab  Nonreactive") == nil)
        #expect(STITextParser().parse("Test Name\tResult\tReference Range\nHIV Ag/Ab\t\tNonreactive") == nil)
    }

    @Test func explicitResultIsNotReplacedByAFollowingReferenceCell() throws {
        let report = try #require(STITextParser().parse("HIV Ag/Ab: Reactive  Nonreactive"))
        #expect(report.results.first?.testName == "HIV Ag/Ab")
        #expect(report.results.first?.result == "Reactive")
    }

    @Test func resultColumnCanFollowAReferenceColumn() throws {
        let report = try #require(STITextParser().parse("""
        Test Name | Reference Range | Result
        HIV Ag/Ab | Nonreactive | Reactive
        """))
        #expect(report.results.first?.result == "Reactive")
        let blankFlag = try #require(STITextParser().parse("Test Name\tResult\tFlag\tReference Range\nHIV Ag/Ab\tReactive\t\tNonreactive"))
        #expect(blankFlag.results.first?.result == "Reactive")
    }

    @Test func numericValuesArePreservedWithoutInterpretation() throws {
        let report = try #require(STITextParser().parse("""
        Test Name | Result | Reference Range
        HSV-1 IgG | 0.12 index | <0.90
        RPR Titer | 1:2 | Nonreactive
        """))
        #expect(report.results.map(\.result) == ["0.12 index", "1:2"])
        // A bare number without a Result header/label may be a reference value.
        #expect(STITextParser().parse("HSV-1 IgG  0.12 index") == nil)
    }

    @Test func missingFieldsAreNotGuessedFromDOBOrFilename() throws {
        let report = try #require(STITextParser().parse("""
        DOB: 01/01/1990
        Date: 01/01/1990
        Patient: ABCDEF
        Patient ID: 12345
        HIV Ag/Ab: Nonreactive
        """))
        #expect(report.patientName == nil)
        #expect(report.date == nil)
    }

    @Test func conflictingPatientsDatesAndAssaysAreRejected() {
        #expect(STITextParser().parse("""
        Patient name: Example, Alex
        Patient name: Example, Jordan
        HIV Ag/Ab: Nonreactive
        """) == nil)
        #expect(STITextParser().parse("""
        Collected: 12/01/2026
        Collected: 12/06/2026
        HIV Ag/Ab: Nonreactive
        """) == nil)
        #expect(STITextParser().parse("""
        HIV Ag/Ab: Reactive
        HIV Ag/Ab: Nonreactive
        """) == nil)
    }

    @Test func repeatedIdenticalRowsAreDeduplicated() throws {
        let report = try #require(STITextParser().parse("""
        HIV Ag/Ab: Nonreactive
        HIV Ag/Ab: Nonreactive
        """))
        #expect(report.results.count == 1)
    }

    @Test func unrelatedDocumentsAndNarrativeAreNotPanels() {
        #expect(STITextParser().parse("Glucose: 90\nReference: Negative") == nil)
        #expect(STITextParser().parse("HIV infection is not detected by this reference description.") == nil)
        #expect(STITextParser().parse("HIV Patient ID 12345: Negative") == nil)
    }
}
