import Foundation

/// Conservative extraction of explicit test/result pairs, not clinical interpretation.
/// Unrecognized rows are omitted; conflicting supported fields reject the report.
/// If no usable pair remains, return no report rather than infer a clinical result.
nonisolated struct STITextParser {
    // The supported groups and public-health sources are documented in README.md.
    // CDC describes HPV DNA/RNA and genotype labels; keep that assay specificity.
    // https://www.cdc.gov/std/treatment-guidelines/hpv-cancer.htm
    private static let hpvNamePattern =
        #"^(?:(?:high[\s-]+risk|low[\s-]+risk|hr)[\s-]+)?(?:hpv(?:[\s-]?(?:\d{1,3}|hr))?\b|human papilloma\s?virus\b).*$"#

    /// Normalize layout spacing, extract explicit pairs, then reject conflicting
    /// patient/date/assay fields so separate report sections are not silently combined.
    func parse(_ text: String) -> STIReport? {
        // PDF text commonly uses nonbreaking spaces. Normalize those while retaining
        // tabs: tabs can represent intentionally empty OCR table cells.
        let lines = text.replacingOccurrences(of: "\u{00A0}", with: " ")
            .components(separatedBy: .newlines)
            // Preserve leading/trailing tab cells reconstructed from an OCR table.
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ")) }
            .filter { !$0.isEmpty }
        var results: [STITestResult] = []
        var tableColumns: (test: Int, result: Int, count: Int, headings: [String])?
        var specimen: String?
        var unsupportedSpecimen = false

        for (index, line) in lines.enumerated() {
            let columns = Self.columns(in: line)
            if let header = Self.resultColumns(in: columns) {
                tableColumns = header
                specimen = Self.specimenName(columns[header.test])
                unsupportedSpecimen = false
                continue
            }
            if let section = Self.specimenName(line) {
                specimen = section
                unsupportedSpecimen = false
                continue
            }
            // Never carry the previous specimen into an unfamiliar Tests section.
            // Resume only at another supported table header, keeping ambiguity visible.
            if Self.captures(#"^tests?\s*[-–—]"#, in: line) != nil {
                tableColumns = nil
                specimen = nil
                unsupportedSpecimen = true
            }
            guard !unsupportedSpecimen else { continue }

            var pair: STITestResult?
            // A known header identifies the actual result column. Require at least
            // the header's cell count so a shortened row is not blindly indexed.
            // Empty cells must remain in place to keep Reference Range out of Result.
            if let tableColumns, columns.count >= tableColumns.count {
                var value = columns[tableColumns.result]
                // A numeric value's explicitly labeled Units cell belongs to that
                // value. Do not append qualitative units or inspect reference ranges.
                if let unit = Self.unitColumn(in: tableColumns.headings),
                   Self.captures(#"^[<>≤≥]?\s*\d+(?:\.\d+)?$"#, in: value) != nil,
                   !columns[unit].isEmpty {
                    value += " " + columns[unit]
                }
                pair = Self.makeResult(name: columns[tableColumns.test], value: value)
            }

            // Also support explicit "HIV Ag/Ab: Nonreactive" / "... Result: ..." lines.
            if pair == nil,
               let captures = Self.captures(#"^(.+?)(?:\s+results?\s*[:=]\s*|:\s*)(.+)$"#, in: line) {
                // Only the first result-side cell is the explicit value; later cells
                // may contain a flag or reference range and must not replace it.
                pair = Self.makeResult(name: captures[0], value: Self.columns(in: captures[1]).first ?? "")
            }

            // A wrapped test name must be followed immediately by an explicit Result
            // label. Bare text on another line could be the reference range.
            if pair == nil, Self.isTestName(line), index + 1 < lines.count {
                let next = lines[index + 1]
                if let value = Self.captures(#"^results?\s*[:=]\s*(.+)$"#, in: next)?.first {
                    pair = Self.makeResult(name: line, value: value)
                }
            }

            if var pair {
                // One assay can legitimately differ by specimen. Retain that source
                // context in the display label rather than merge, discard, or reject
                // a rectal positive merely because its urine counterpart is negative.
                if let specimen {
                    pair = STITestResult(testName: "\(pair.testName) [\(specimen)]", result: pair.result)
                }
                // Repeated headers/pages may repeat an identical result. Conflicting
                // values for the same assay make the document ambiguous, so skip it.
                if let existing = results.first(where: {
                    $0.testName.caseInsensitiveCompare(pair.testName) == .orderedSame
                }) {
                    // Case alone is never a clinical difference. Preserve the first
                    // source spelling while rejecting genuinely different values.
                    guard existing.result.caseInsensitiveCompare(pair.result) == .orderedSame else { return nil }
                } else {
                    results.append(pair)
                }
            }
        }

        guard !results.isEmpty, results.count <= 100 else { return nil }
        // Missing metadata stays nil. Accept repeated case-only spellings, but do
        // not choose arbitrarily between different patients or equally preferred dates.
        let names = lines.compactMap(Self.patientName)
        guard Set(names.map { $0.lowercased() }).count <= 1 else { return nil }
        let dates = lines.compactMap(Self.collectionDate)
        guard Set(dates.map { $0.lowercased() }).count <= 1 else { return nil }

        let report = STIReport(
            patientName: names.first,
            date: dates.first,
            dateLabel: dates.isEmpty ? nil : "Collection date",
            results: results
        )
        return report.isValid ? report : nil
    }

    /// Shared with OCR layout reconstruction so blank flag/result cells stay in place.
    static func resultColumns(in columns: [String]) -> (test: Int, result: Int, count: Int, headings: [String])? {
        let headings = columns.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard let test = headings.firstIndex(where: {
            ["test", "test name", "analysis", "analyte", "component"].contains($0) || specimenName($0) != nil
        }),
              let result = headings.firstIndex(where: { ["result", "results", "value"].contains($0) }) else { return nil }
        return (test, result, columns.count, headings)
    }

    private static func unitColumn(in headings: [String]) -> Int? {
        headings.firstIndex { ["unit", "units"].contains($0) }
    }

    /// Only explicit, recognized specimen headings may qualify a result label.
    static func specimenName(_ heading: String) -> String? {
        if captures(#"^std panel\s*[-–—]\s*swab$"#, in: heading) != nil { return "Swab" }
        guard let name = captures(#"^tests?\s*[-–—]\s*(dbs|urine|throat swab|rectal swab)$"#, in: heading)?.first else { return nil }
        switch name.lowercased() {
        case "dbs": return "DBS"
        case "urine": return "Urine"
        case "throat swab": return "Throat swab"
        case "rectal swab": return "Rectal swab"
        default: return nil
        }
    }

    /// Shared by extraction and saved-file validation; a disease mentioned in prose
    /// is insufficient evidence that the line is an actual assay label.
    static func isTestName(_ value: String) -> Bool {
        let label = value.trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty, label.count <= 180 else { return false }
        guard !label.contains(":"), !label.contains("|"),
              captures(#"\b(negative|positive|non[\s-]?reactive|reactive|detected|results?)\b"#, in: label) == nil else { return false }
        let isHPV = captures(hpvNamePattern, in: label) != nil
        // "High-risk" is part of real HPV assay names. Exempt that qualifier only
        // for HPV, while still rejecting risk assessments, vaccine records, and prose.
        let proseLabel = isHPV ? label.replacingOccurrences(
            of: #"\b(?:high|low)[\s-]+risk\b"#,
            with: "", options: [.regularExpression, .caseInsensitive]
        ) : label
        // Exclude explanatory prose and reference-range headings that mention an STI.
        guard captures(#"\b(reference|range|normal|expected|interpretation|counsell?ing|information|recommend|history|risk|assessment|vaccine|vaccination|patient|dob|birth|mrn|address|phone|email|ssn|account|gender)\b"#, in: proseLabel) == nil else {
            return false
        }
        if isHPV { return true }
        // Match the species, not generic Mycoplasma or "MG" (also a lab abbreviation
        // for magnesium). CDC identifies M. genitalium/Mgen as a common STI.
        // https://www.cdc.gov/mgen/about/index.html
        // Syphilis assay aliases (VDRL, TP-PA, FTA-ABS) are named by CDC:
        // https://www.cdc.gov/std/treatment-guidelines/syphilis.htm
        // Some reports use "Herpes 2 IgG" instead of an HSV/simplex prefix. Limit
        // numeric aliases to types 1/2; other generic herpes labels stay excluded.
        return captures(#"^(?:(?:mycoplasma|mycopl\.)\s*genitalium\b|m(?:\.\s*|\s+)genitalium\b|mgen\b).*$"#, in: label) != nil || captures(
            #"^(?:hiv(?:[-\s]?[12])?\b|human immunodeficiency\b|(?:chlamydia(?: trachomatis)?|chlam\.\s*trachomatis)\b|c\.\s*trachomatis\b|(?:neisseria|neiss\.)\s*gonorrhoeae\b|n\.\s*gonorrhoeae\b|gonorrh(?:oea|ea)\b|syphilis\b|rpr\b|rapid plasma reagin\b|vdrl\b|venereal disease research laboratory\b|tp[\s-]?pa\b|fta[\s-]?abs\b|treponema pallidum\b|t\.\s*pallidum\b|hepatitis [bc]\b|hbsag\b|hbv\b|hcv\b|hsv[-\s]?[12]?\b|herpes(?: simplex| [12])\b|genital herpes\b|(?:trichomonas(?: vaginalis)?|trichom\.\s*vaginalis)\b|trichomoniasis\b|t\.\s*vaginalis\b).*$"#,
            in: label
        ) != nil
    }

    static func isResultValue(_ value: String) -> Bool {
        guard value.count <= 100 else { return false }
        // Preserve numeric values/units without interpreting a threshold or converting
        // them to positive/negative. No reference ranges or narrative comments are saved.
        return captures(
            #"^(?:negative|positive|non[\s-]?reactive|reactive|not detected|detected|equivocal|indeterminate|inconclusive|pending|invalid|not performed|cancelled|canceled|[<>≤≥]?\s*\d+(?:\.\d+)?(?:\s*(?:index|ratio|s/co|coi|iu/ml|miu/ml|u/ml|copies/ml))?|\d+:\d+)$"#,
            in: value.trimmingCharacters(in: .whitespaces)
        ) != nil
    }

    private static func makeResult(name: String, value: String) -> STITestResult? {
        let name = name.trimmingCharacters(in: .whitespaces)
        // Callers have already selected one value cell. Validate both fields again
        // before constructing the only kind of row allowed into a saved report.
        let value = value.trimmingCharacters(in: .whitespaces)
        guard isTestName(name), isResultValue(value) else { return nil }
        return STITestResult(testName: name, result: value)
    }

    private static func columns(in line: String) -> [String] {
        // PDF text and OCR rows preserve column gaps as tabs or multiple spaces.
        line.replacingOccurrences(of: #"\s*\|\s*|\t| {2,}"#, with: "\t", options: .regularExpression)
            .components(separatedBy: "\t")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            // Preserve empty cells: dropping one could turn a reference into a result.
    }

    private static func patientName(_ line: String) -> String? {
        // Require an explicit name label, then stop at another column or PII label.
        // Nearby DOB/ID/address text must not become part of the exported name.
        guard let value = captures(#"^patient(?:'s)? (?:full )?name\s*:\s*(.+)$"#, in: line)?.first else {
            return nil
        }
        let firstCell = columns(in: value).first ?? ""
        let name = firstCell.replacingOccurrences(
            of: #"\b(?:dob|date of birth|age|sex|gender|mrn|patient id|address|phone)\b.*$"#,
            with: "", options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespaces)
        guard name.count <= 100,
              captures(#"^[\p{L}][\p{L}\s.,'’-]*$"#, in: name) != nil else { return nil }
        return name
    }

    private static func collectionDate(_ line: String) -> String? {
        guard let parts = captures(
            #"^(collection date|date collected|collected|specimen collected|sample collected|sampling date(?:\s*/\s*time)?)\s*:\s*(.+)$"#,
            in: line
        ), let date = captures(
            #"^(\d{4}-\d{2}-\d{2}|\d{1,2}[./-]\d{1,2}[./-]\d{4}|[A-Za-z]{3,9} \d{1,2},? \d{4})(?:\b|$)"#,
            in: parts[1]
        )?.first else { return nil }
        // Validate the date but retain its source spelling to avoid changing ambiguous
        // month/day ordering. DOB is deliberately never a report-date fallback.
        let formatter = DateFormatter()
        // A fixed parsing locale/time zone keeps validation independent of the device's
        // display preferences. The accepted source string itself is not reformatted.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.isLenient = false
        let formats = ["yyyy-MM-dd", "M/d/yyyy", "M-d-yyyy", "d.M.yyyy", "MMM d, yyyy", "MMMM d, yyyy", "MMM d yyyy", "MMMM d yyyy"]
        guard formats.contains(where: { formatter.dateFormat = $0; return formatter.date(from: date) != nil }) else { return nil }
        // Only the explicitly labeled collection/sampling date is retained. Received,
        // completed, reported, performed, and birth dates are never fallback values.
        return date
    }

    /// Centralize case-insensitive NSRegularExpression matching so labels and result
    /// tokens use the same policy, while returned text retains the source spelling.
    private static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
            return nil
        }
        if match.numberOfRanges == 1 {
            guard let range = Range(match.range, in: text) else { return nil }
            return [String(text[range])]
        }
        // Convert Foundation's UTF-16 capture offsets to Swift String indices; this
        // preserves names with non-ASCII letters instead of slicing by byte offsets.
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }
}
