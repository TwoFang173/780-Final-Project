import SwiftUI

/// Every valid API request requires a fresh, foreground approval of one saved snapshot.
/// A URL scheme cannot identify the calling app; never display a caller-supplied brand.
struct ResultsShareConsentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    // Keep one approval's report bytes in view memory only; reopening the flow loads
    // a new snapshot and requires new approval rather than remembering permission.
    @State private var model: ResultsSharingModel

    init(request: LocalResultsAPI.Request) {
        _model = State(initialValue: ResultsSharingModel(request: request))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Label("Share saved results?", systemImage: "hand.raised.fill")
                        .font(.title2.bold())
                        .accessibilityIdentifier("sharing.title")
                    Text("Destination scheme (identity unverified)")
                        .font(.headline)
                    Text(model.request.callback.scheme ?? "")
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                    Text("Continue only if you just requested this from an app you trust. iOS cannot verify an app's identity from this scheme.")
                    Text("Sharing includes the name, date, test names, and results shown below. The receiving app can keep or upload its copy under its own policies. No original PDF or other extracted fields are sent.")
                    Text("This sends the current saved display. It may be older than PDFs in your folder. Close and update your status from the dashboard first if needed.")
                        .foregroundStyle(.secondary)
                    if model.isLoading {
                        ProgressView("Loading saved display…")
                    }
                    if let message = model.message {
                        Text(message)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("sharing.message")
                    }
                }
                .padding(24)
                if let snapshot = model.snapshot {
                    // Preview the same immutable snapshot that will be encrypted,
                    // even if Files or another app window changes the saved JSON.
                    ReportResultsView(report: snapshot.report)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(AppIdentity.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Closing/swiping sends nothing. The caller's pending request expires.
                    Button("Close") { dismiss() }
                        .disabled(model.isReturning)
                }
            }
            .safeAreaInset(edge: .bottom) {
                // Keep consent choices reachable while long reports scroll, and block
                // repeated sends while iOS is deciding whether it can route a callback.
                VStack(spacing: 12) {
                    if model.snapshot != nil && model.failure == nil {
                        Button("Share saved JSON") { model.approve(openURL: returnToCaller) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("sharing.approve")
                    } else if let failure = model.failure {
                        Button("Return without results") { model.returnFailure(failure, openURL: returnToCaller) }
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Don't share") { model.returnFailure(.declined, openURL: returnToCaller) }
                        .buttonStyle(.bordered)
                }
                .disabled(model.isLoading || model.isReturning)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
            }
            .tint(.teal)
        }
        // Closing is allowed before sending. While routing, hold the view steady so a
        // swipe cannot race its callback or make delivery status belong to another sheet.
        .interactiveDismissDisabled(model.isReturning)
        .task { await model.load() }
        .onChange(of: model.didReturn) { _, returned in
            if returned { dismiss() }
        }
    }

    /// SwiftUI supplies system URL routing; the model owns consent/double-send rules.
    /// Hop completion onto MainActor explicitly before it changes observed UI state.
    private func returnToCaller(_ url: URL, completion: @escaping @MainActor (Bool) -> Void) {
        openURL(url) { accepted in
            Task { @MainActor in
                completion(accepted)
            }
        }
    }
}
