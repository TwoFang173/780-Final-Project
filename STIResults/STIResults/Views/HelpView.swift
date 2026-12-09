import SwiftUI

/// Gives users the steps for adding reports, viewing results, and managing local files.
struct HelpView: View {
    // Read dismiss in this destination's environment so Back pops Help, rather than
    // dismissing the dashboard or starting a second copy of the app's launch flow.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // List/Section supply native scrolling and readable groups. Keep implementation
        // and protocol details in the README rather than the user's instructions.
        List {
            Section {
                Text("Using \(AppIdentity.name)")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("help.title")
                Text("A simple way to display selected details from your STD/STI lab reports. No account, login, or sign-in is needed.")
            }

            Section("1. Add your reports") {
                Text("Save your downloaded lab-report PDFs in the \(ResultsFolder.name) folder. The app creates this folder the first time you open it.")

                // Both the displayed app name and actual input-folder name come from
                // their shared definitions, keeping these instructions consistent.
                Text("Files > Browse > On My iPhone / On My iPad > \(AppIdentity.name) > \(ResultsFolder.name)")
                    .font(.callout.weight(.medium))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("help.folderPath")

                Text("English PDFs, including scanned PDFs, are supported up to 25 MB and 40 pages per file.")
            }

            Section("2. View your results") {
                Text("Choose Find \(AppIdentity.name) to find the most recent readable results report in your \(ResultsFolder.name) folder. When saved results are displayed, choose Update \(AppIdentity.name) to refresh them.")
                Text("The displayed results are saved as a separate file on this device only.")
                Text("Results that are not found in your report are not displayed.")
                Text("Date collected shows when your sample was provided. If that date is missing, it shows Not found in report. Received, completion, and report dates are not displayed.")
            }

            Section("3. Future app integrations") {
                Text("API integration with other apps is under development.")
            }

            Section("Privacy and your data") {
                Text("Report processing happens on your device. No account, login, or analytics are used.")
                Text("Your PDFs and saved results contain personal health information. They remain in the \(ResultsFolder.name) folder until you remove them in Files.")
                Text("To remove all stored results, delete both your original PDFs and the saved results file.")
            }

            Section("Removing the app") {
                Text("Delete App removes the app's local folder and its contents. Offload App keeps its documents and data. Copies you keep elsewhere and device backups are outside the app's control.")
            }
        }
        // Remove List's default fill so the same static blue background remains
        // visible around its readable system rows and behind the navigation bar.
        .scrollContentBackground(.hidden)
        .background { AppBackground(showsParticles: true) }
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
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
        .tint(Color(red: 0.60, green: 0.92, blue: 0.85))
        .preferredColorScheme(.dark)
    }
}

#Preview("Help") {
    NavigationStack {
        HelpView()
    }
}
