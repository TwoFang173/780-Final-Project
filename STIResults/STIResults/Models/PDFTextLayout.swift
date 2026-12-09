import CoreGraphics
import Foundation

/// Normalized, lower-left-origin geometry shared by PDFKit text and Vision OCR.
nonisolated struct PDFTextFragment {
    let text: String
    let box: CGRect
}

/// Actual header positions from one PDF page, reusable on a continuation page.
nonisolated struct PDFTableLayout {
    let headings: [String]
    let anchors: [CGFloat]
    var canContinue: Bool {
        guard let columns = STITextParser.resultColumns(in: headings) else { return false }
        // Never assign a prior page's specimen to a new, unlabeled specimen section.
        return STITextParser.specimenName(headings[columns.test]) == nil
    }
}

/// Rebuilds visual rows instead of trusting the order text was written into a PDF.
nonisolated enum PDFTextLayout {
    static func reconstruct(_ fragments: [PDFTextFragment]) -> String {
        var table: PDFTableLayout?
        return reconstruct(fragments, continuing: &table)
    }

    static func reconstruct(_ fragments: [PDFTextFragment], continuing table: inout PDFTableLayout?) -> String {
        let ordered = fragments.filter { !$0.box.isEmpty && !$0.box.isInfinite && !$0.box.isNull }
            .sorted { $0.box.midY == $1.box.midY ? $0.box.minX < $1.box.minX : $0.box.midY > $1.box.midY }
        guard !ordered.isEmpty else { return "" }
        var rows: [[PDFTextFragment]] = []
        for fragment in ordered {
            // Tolerate modest baseline/font differences without joining adjacent lines.
            if let anchor = rows.last?.first,
               abs(anchor.box.midY - fragment.box.midY) <= max(anchor.box.height, fragment.box.height) * 0.75 {
                rows[rows.count - 1].append(fragment)
            } else {
                rows.append([fragment])
            }
        }

        // Repeat a real preceding generic header in the reconstructed text, so a
        // continuation page can be parsed independently without guessing its columns.
        var output = table.map { [$0.headings.joined(separator: "\t")] } ?? []
        var metadataRegion = true
        for row in rows {
            var cells: [(text: String, box: CGRect)] = []
            var previous: CGRect?
            for fragment in row.sorted(by: { $0.box.minX < $1.box.minX }) {
                var sameColumn = true
                if let last = previous, let table {
                    sameColumn = column(at: last.minX, in: table) == column(at: fragment.box.minX, in: table)
                }
                if let last = previous,
                   sameColumn,
                   fragment.box.minX - last.maxX <= max(last.height, fragment.box.height) * 2,
                   !cells.isEmpty {
                    let index = cells.count - 1
                    cells[index].text += " " + fragment.text
                    cells[index].box = cells[index].box.union(fragment.box)
                } else {
                    cells.append((fragment.text, fragment.box))
                }
                previous = fragment.box
            }
            if STITextParser.resultColumns(in: cells.map(\.text)) != nil {
                table = PDFTableLayout(headings: cells.map(\.text), anchors: cells.map(\.box.minX))
                metadataRegion = false
                output.append(cells.map(\.text).joined(separator: "\t"))
                continue
            }
            if metadataRegion {
                let fields = metadataLines(cells)
                if !fields.isEmpty { output.append(contentsOf: fields); continue }
            }
            if let first = cells.first, STITextParser.isTestName(first.text) {
                metadataRegion = false
                if let table {
                    // Preserve empty Flag/Result/Reference cells by their physical
                    // header positions. A reference must never fill an absent Result.
                    var aligned = Array(repeating: "", count: table.anchors.count)
                    for cell in cells {
                        guard let index = table.anchors.indices.min(by: {
                            abs(table.anchors[$0] - cell.box.minX) < abs(table.anchors[$1] - cell.box.minX)
                        }) else { continue }
                        aligned[index] += (aligned[index].isEmpty ? "" : " ") + cell.text
                    }
                    output.append(aligned.joined(separator: "\t"))
                    continue
                }
            }
            // Retain explicitly wrapped specimen/method qualifiers after a result
            // row. Free-form interpretation prose is never attached to an assay.
            if cells.count == 1, let last = output.last, let table,
               cells[0].text.range(of: #"^(?:serum|plasma|\((?:eia|elisa|pcr|naat|clia)\))$"#,
                                   options: [.regularExpression, .caseInsensitive]) != nil {
                var columns = last.components(separatedBy: "\t")
                if let indices = STITextParser.resultColumns(in: table.headings),
                   columns.count == table.headings.count,
                   STITextParser.isTestName(columns[indices.test]), !columns[indices.result].isEmpty {
                    columns[indices.test] += " " + cells[0].text
                    output[output.count - 1] = columns.joined(separator: "\t")
                    continue
                }
            }
            output.append(cells.map(\.text).joined(separator: "\t"))
        }
        return output.joined(separator: "\n")
    }

    private static func column(at x: CGFloat, in table: PDFTableLayout) -> Int {
        // A small left gutter accommodates centered headings. Preventing word
        // merges across these starts keeps long assay names out of Result/Flag.
        table.anchors.lastIndex { x >= $0 - 0.025 } ?? 0
    }

    private static func metadataField(_ text: String) -> (kind: String, value: String)? {
        let parts = text.components(separatedBy: ":")
        let label = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let kind: String
        switch label {
        case "name", "patient name", "patient's name", "patient full name": kind = "Patient name"
        case "patient": kind = "Patient"
        case "collected", "collection date", "date collected", "specimen collected", "sample collected",
             "sampling date / time", "sampling date/time", "sampling date": kind = "Collection date"
        case "dob", "date of birth", "gender", "age", "sex", "received", "reported", "completed",
             "receipt date / time", "report date", "lab no.", "lab no", "ref by", "a/c status",
             "report status", "patient idno", "patient id", "accession #": kind = "ignored"
        default: return nil
        }
        return (kind, parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces))
    }

    private static func metadataLines(_ cells: [(text: String, box: CGRect)]) -> [String] {
        var fields: [String] = []
        var index = 0
        while index < cells.count {
            guard let field = metadataField(cells[index].text) else { index += 1; continue }
            var value = field.value
            let labelBox = cells[index].box
            // Some forms put ':' in a cell of its own. Consume it, then pair only
            // the neighboring value within this form row, never another field label.
            if value.isEmpty, index + 1 < cells.count, cells[index + 1].text == ":" { index += 1 }
            if value.isEmpty, index + 1 < cells.count {
                let next = cells[index + 1]
                if metadataField(next.text) == nil, !next.text.hasSuffix(":"),
                   next.box.minX - labelBox.maxX < 0.20 {
                    value = next.text.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
                    index += 1
                }
            }
            if field.kind != "ignored", !value.isEmpty {
                if field.kind != "Patient" || value.split(whereSeparator: \.isWhitespace).count >= 2 {
                    let label = field.kind == "Patient" ? "Patient name" : field.kind
                    fields.append("\(label): \(value)")
                }
            }
            index += 1
        }
        return fields
    }
}
