import SwiftUI

/// Neutral, scroll-friendly presentation of source values without declaring a health status.
struct ReportResultsView: View {
    let report: STIReport

    var body: some View {
        let header = report.header
        // The dashboard and consent preview provide their own ScrollView. Reusing
        // this lazy content avoids nested scrolling and keeps both presentations aligned.
        LazyVStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                // Collection anchors these results to the sample supplied. Never
                // substitute a received, completion, reporting, DOB, or file date.
                Text("Name on report")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(header.patientName)
                    .font(.largeTitle.weight(.bold))
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("report.patientName")
                Text("Date collected")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Text(header.collectionDate)
                    .font(.title3.weight(.semibold))
                    .accessibilityIdentifier("report.collectionDate")
            }

            Text("Results")
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report.resultsHeading")

            // Text, Dynamic Type, and vertical cards avoid a wide table on small screens.
            // Results keep their source spelling; numeric values are not reclassified.
            ForEach(report.results) { result in
                VStack(alignment: .leading, spacing: 10) {
                    Text(result.testName)
                        .font(.headline)
                    Text(result.result)
                        .font(.title3.weight(.semibold))
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(.background, in: RoundedRectangle(cornerRadius: 18))
                // Read the assay together with its value so VoiceOver retains the
                // clinical association as the user moves between cards.
                .accessibilityElement(children: .combine)
            }

            Text("Check these extracted values against the original report. This display does not verify the report or interpret your health status.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("One display file is saved on this device until you replace or delete it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .accessibilityIdentifier("dashboard.results")
    }
}
