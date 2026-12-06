import SwiftUI

/// Explains local PDF scanning, saved-display priority, and what information is retained.
struct HelpView: View {
    // Read dismiss in this destination's environment so Back pops Help, rather than
    // dismissing the dashboard or starting a second copy of the app's launch flow.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // List/Section supply system scrolling and readable groups for long help text.
        // This view explains the workflow without requesting filesystem or API work.
        List {
            Section {
                Text("Using \(AppIdentity.name)")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("help.title")
                Text("A simple way to display selected details from your STD/STI lab reports. No account, login, or sign-in is needed.")
            }

            Section("1. Add your reports") {
                Text("The app creates its own \(ResultsFolder.name) folder when you first open it.")
                Text("In Files, choose Browse, then On My iPhone or On My iPad. Open the app's folder, then \(ResultsFolder.name).")

                // Both the displayed app name and actual input-folder name come from
                // their shared definitions, keeping these instructions consistent.
                Text("Files > Browse > On My iPhone / On My iPad > \(AppIdentity.name) > \(ResultsFolder.name)")
                    .font(.callout.weight(.medium))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("help.folderPath")

                Text("Save or move downloaded lab-report PDFs directly into this folder. Selectable-text PDFs and scanned PDFs are supported. This version reads English reports, up to 25 MB and 40 pages per PDF.")
            }

            Section("2. View your results") {
                Text("Without a saved display, the app tries PDFs from newest file-modification date to oldest. It skips its own generated displays and keeps looking until it finds clear STI test/result pairs. If none are found, the dashboard shows Nothing to show yet.")
                Text("Recognized test groups include chlamydia, gonorrhea, hepatitis B and C, herpes simplex, HIV, HPV, Mycoplasma genitalium (Mgen), syphilis, and trichomoniasis. Test names and results are matched without regard to capitalization.")
                Text("Only results actually found in the report are shown. A missing test is not treated as a negative result, and Pap/cytology findings are not used to infer an HPV result.")
                Text("PDFKit reads selectable text, and Vision recognizes text in scanned pages on this device. The display shows the name on the report first, then Date tests were done, then the test names and result values. An explicitly labeled test/performed date is preferred.")
                Text("If the performed date is missing, Date tests were done says Not found in report. Any available specimen collection or report-issued date is shown separately under its actual label. Names and dates are never filled from the filename, your device, today's date, or date of birth.")
                Text("Extraction can miss or misread text. Compare the display with the original report. Reference ranges are not results, numeric values are not interpreted as positive or negative, and unfamiliar or ambiguous layouts may be skipped.")
            }

            Section("3. Use or replace the saved display") {
                Text("After finding results, the app saves one minimized display file:")
                Text(SavedSTIReport.fileName)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                Text("This file is always loaded by default once it exists, even if you add a newer PDF or remove the original. Pulling down or returning to the app reloads this saved display.")
                Text("Choose Scan for new results to search the source PDFs again. A successful scan overwrites the same display file. If no usable results are found, your previous display is kept and a message explains that. No display history is created.")
                Text("A damaged saved display is not silently replaced. Choose Scan for new results to rebuild it from a readable PDF, or remove the saved file in Files.")
            }

            Section("4. Share with a cooperating app") {
                Text("An app that implements the local results API can open a sharing request here. Review the destination scheme and the saved results, then choose Share saved JSON or Don't share. There is no automatic background access.")
                Text("The preview includes the selected person's name, date, test names, and results. Only the existing saved summary is shared; the API does not scan PDFs or send the original documents. Close and scan from the dashboard first if you need an updated display.")
                Text("The destination scheme is unverified: it cannot prove an app's identity. Approve only a request you just started in an app you trust. The response is encrypted for that request, but it does not certify the report or the receiving app.")
                Text("Another app must implement this protocol before it can receive results. Installing a particular app alone does not connect it. The receiver can retain or upload its copy under its own policies. Closing this screen sends nothing; the other app's request expires.")
            }

            Section("Privacy and your data") {
                Text("PDF reading, OCR, and extraction run on this device. The app has no remote services, analytics, or account system, and it does not log report contents. Sending an encrypted summary to another app requires your approval for each request.")
                Text("The app now retains one JSON summary containing the selected name, date, test names, and results. It does not save the original extracted text, other personal fields, extra PDF copies, or a history of displays.")
                Text("The original files you add remain in the \(ResultsFolder.name) folder, including any personal information they contain. Remove them in Files when you no longer want them stored. The app does not automatically delete source files.")
                Text("The person's name and health results are identifying and sensitive information. The saved summary is accessible in Files along with the original PDFs. To stop storing these results, remove both the summary and source PDFs; if only the summary is removed, the app can rebuild it from remaining PDFs.")
            }

            Section("Removing the app") {
                Text("Delete App removes the app's local folder and its contents. Offload App keeps its documents and data. Copies you keep elsewhere and device backups are outside the app's control.")
            }
        }
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        // A labeled Back button stays visible even when the long instructions scroll.
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .labelStyle(.titleAndIcon)
                .accessibilityIdentifier("help.back")
                .accessibilityHint("Return to the dashboard")
            }
        }
        .tint(.teal)
    }
}

#Preview("Help") {
    NavigationStack {
        HelpView()
    }
}
