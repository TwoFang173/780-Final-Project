import SwiftUI

/// Owns the temporary launch flow without saving an onboarding flag or user data.
struct ContentView: View {
    // @State belongs to this scene's view lifetime; no onboarding choice, external
    // request, or error is written to UserDefaults or another persistent store.
    @State private var isShowingIntro = true
    @State private var sharingRequest: LocalResultsAPI.Request?
    @State private var linkError: String?

    var body: some View {
        ZStack {
            // Wait for the normal dashboard flow before starting its automatic scan.
            // A cold-start API link can therefore review an existing summary without
            // mounting a dashboard that would otherwise scan when no summary exists.
            if !isShowingIntro && sharingRequest == nil {
                DashboardView()
            } else {
                Color(.systemGroupedBackground).ignoresSafeArea()
            }

            if isShowingIntro {
                IntroView(onFinish: finishIntro)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        // SwiftUI receives custom URL schemes for both cold starts and an open app.
        // Parsing alone never exports data; the sheet owns per-request user consent.
        .onOpenURL(perform: receiveAPIRequest)
        // Item-driven presentation also clears the request when the sheet is dismissed,
        // allowing another request only after the current consent flow has closed.
        .sheet(item: $sharingRequest) { request in
            ResultsShareConsentView(request: request)
        }
        .alert("Could not open request", isPresented: Binding(
            get: { linkError != nil },
            set: { if !$0 { linkError = nil } }
        )) {
            Button("OK", role: .cancel) { linkError = nil }
        } message: {
            Text(linkError ?? "")
        }
    }

    private func receiveAPIRequest(_ url: URL) {
        // Do not let a second incoming link replace a destination being reviewed.
        guard sharingRequest == nil else {
            linkError = "Finish or close the current sharing request first."
            return
        }
        do {
            let request = try LocalResultsAPI.parseRequest(url)
            isShowingIntro = false
            sharingRequest = request
        } catch {
            // No callback on invalid/expired input: even its destination is untrusted.
            linkError = "This sharing link is invalid or expired. Request a new link in the other app."
        }
    }

    /// SwiftUI crossfades the intro away after its title leaves, revealing the dashboard.
    private func finishIntro() {
        withAnimation(.easeInOut(duration: 0.35)) {
            isShowingIntro = false
        }
    }
}

#Preview("Launch flow") {
    ContentView()
}
