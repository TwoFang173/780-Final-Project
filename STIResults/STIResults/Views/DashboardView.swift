import SwiftUI

/// Loads the saved display by default; a user action explicitly searches for a replacement.
struct DashboardView: View {
    @Environment(\.scenePhase) private var scenePhase
    // SwiftUI observes this scene's presentation model. File/scan decisions remain
    // testable independently of the view, and no second persistent cache is created.
    @State private var model = DashboardModel()
    @State private var requestID = UUID()
    @State private var scanNewFiles = false

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                // Center the blank state on a normal screen, but allow scrolling when
                // larger Dynamic Type or a smaller window needs more vertical space.
                ScrollView {
                    VStack(spacing: 20) {
                        if let notice = model.notice {
                            Text(notice)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 24)
                        }
                        if let errorMessage = model.errorMessage, model.report != nil {
                            Text(errorMessage)
                                .font(.callout)
                                .padding(.horizontal, 24)
                        }
                        if let report = model.report {
                            ReportResultsView(report: report)
                        } else {
                            dashboardContent
                        }
                        if model.isWorking, model.report != nil {
                            ProgressView("Scanning on this device...")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .refreshable {
                    // Pull-to-refresh reloads the default; it never opts into replacing it.
                    requestDefault()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Toolbar placements keep the configured name and Help in opposite
                // top corners without relying on screen coordinates or fixed widths.
                ToolbarItem(placement: .topBarLeading) {
                    Text(AppIdentity.name)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("dashboard.title")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // NavigationStack owns the pushed Help view and restores this
                    // dashboard, including its temporary state, when the user goes back.
                    NavigationLink {
                        HelpView()
                    } label: {
                        Label("Help", systemImage: "questionmark.circle")
                    }
                    .labelStyle(.titleAndIcon)
                    .accessibilityIdentifier("dashboard.help")
                }
            }
            .tint(.teal)
            .safeAreaInset(edge: .bottom) {
                // This is the explicit authorization to replace the fixed saved display.
                // Keep it visible while the list of individual test results scrolls.
                Button {
                    scanNewFiles = true
                    requestID = UUID()
                } label: {
                    Label("Scan for new results", systemImage: "doc.text.magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isWorking)
                .accessibilityIdentifier("dashboard.scan")
                .padding()
                .background(.regularMaterial)
            }
            // SwiftUI cancels an obsolete request. Repository operations run serially on
            // their own actor; request IDs also prevent late work replacing newer UI state.
            .task(id: requestID) {
                let shouldScan = scanNewFiles
                scanNewFiles = false
                await model.load(scanNew: shouldScan)
            }
            // SwiftUI's scene lifecycle lets returning from Files repair a removed folder.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    requestDefault()
                }
            }
        }
    }

    @ViewBuilder
    private var dashboardContent: some View {
        // Keep loading and failures distinct from an actual empty search. Otherwise a
        // locked/damaged report could be presented as if there were no results at all.
        if model.isWorking {
            ProgressView("Reading results on this device...")
        } else if let errorMessage = model.errorMessage {
            ContentUnavailableView {
                Label("Results unavailable", systemImage: "exclamationmark.triangle")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("Try Again", action: requestDefault)
                    .buttonStyle(.bordered)
            }
            .accessibilityIdentifier("dashboard.error")
        } else {
            ContentUnavailableView {
                Label("Nothing to show yet", systemImage: "tray")
            } description: {
                Text("No readable STI results were found. Add a lab-report PDF to the \(ResultsFolder.name) folder, then choose Scan for new results. Open Help for the steps.")
            }
            .accessibilityIdentifier("dashboard.empty")
        }
    }

    /// Refresh through the saved-display priority rule; clear any pending explicit
    /// replacement intent so foreground changes cannot authorize replacing a saved file.
    private func requestDefault() {
        scanNewFiles = false
        requestID = UUID()
    }

}

#Preview("Default dashboard") {
    DashboardView()
}
