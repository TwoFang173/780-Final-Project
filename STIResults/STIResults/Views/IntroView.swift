import SwiftUI

/// A short welcome that introduces the app, then automatically reveals the dashboard.
struct IntroView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = Phase.waiting
    @State private var hasFinished = false

    private let automaticallyAdvances: Bool
    private let onFinish: () -> Void

    private enum Phase {
        case waiting
        case visible
        case departing
    }

    // A nonadvancing preview lets the title and particles be inspected in Xcode.
    // The real app uses the default automatic transition and can also skip with Continue.
    init(automaticallyAdvances: Bool = true, onFinish: @escaping () -> Void) {
        self.automaticallyAdvances = automaticallyAdvances
        self.onFinish = onFinish
    }

    var body: some View {
        ZStack {
            // Native gradients give the intro its depth without image assets or downloads.
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.09, blue: 0.16), Color(red: 0.06, green: 0.19, blue: 0.25)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay {
                RadialGradient(
                    colors: [Color.teal.opacity(0.25), .clear],
                    center: .center,
                    startRadius: 20,
                    endRadius: 340
                )
            }
            .ignoresSafeArea()

            // Read the system's Reduce Motion setting through SwiftUI's environment.
            // A static background and fades replace both particles and horizontal travel.
            if !reduceMotion {
                IntroParticleField(isActive: scenePhase == .active)
                    .ignoresSafeArea()
            }

            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    brand
                        .frame(maxWidth: .infinity)
                        .offset(x: titleOffset(for: geometry.size.width))
                        .opacity(phase == .visible ? 1 : 0)

                    Spacer(minLength: 24)

                    VStack(spacing: 20) {
                        Text("No account. No sign-in.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.65))

                        // Continue gives immediate access even while the automatic
                        // sequence is running. Completion is guarded against double taps.
                        Button(action: finish) {
                            HStack(spacing: 10) {
                                Text("Continue")
                                Image(systemName: "arrow.right")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 14)
                            .background(.white.opacity(0.10), in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("intro.continue")
                        .accessibilityHint("Open the dashboard")
                    }
                    .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 32)
                // Clip only the moving content, leaving the background full screen.
                .clipped()
            }
        }
        // SwiftUI cancels this task when the intro disappears or the scene phase changes.
        // Returning from the background restarts an interrupted intro; no timer survives it.
        .task(id: scenePhase) {
            guard scenePhase == .active, !hasFinished else { return }
            await playIntro()
        }
    }

    // Keep the name in the shared configuration. The original named-image emblem
    // shares its geometry with the Home Screen icon; no SF Symbol becomes a logo.
    // Hide the decorative badge from VoiceOver so it does not interrupt the name.
    private var brand: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.06))
                Circle()
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                Image("StatusEmblem")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 62, height: 62)
            }
            .frame(width: 92, height: 92)
            .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text(AppIdentity.name)
                    .font(.largeTitle.weight(.semibold))
                    .tracking(-0.8)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("intro.appName")

                Text("Your results, simply.")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
            }
        }
    }

    /// Use the available screen width so the title starts and ends fully out of view.
    private func titleOffset(for width: CGFloat) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch phase {
        case .waiting: return -width
        case .visible: return 0
        case .departing: return width
        }
    }

    /// Swift concurrency's cancellable sleep spaces the animation without blocking UI.
    /// withAnimation interpolates position and opacity between the three visual phases.
    private func playIntro() async {
        phase = .waiting

        do {
            try await Task.sleep(for: .milliseconds(100))
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.8, dampingFraction: 0.85)) {
                phase = .visible
            }

            guard automaticallyAdvances else { return }
            try await Task.sleep(for: .seconds(2.2))
            withAnimation(.easeInOut(duration: reduceMotion ? 0.25 : 0.6)) {
                phase = .departing
            }

            try await Task.sleep(for: .seconds(reduceMotion ? 0.25 : 0.6))
            try Task.checkCancellation()
            finish()
        } catch {
            // Task.sleep throws on cancellation. An interrupted intro must not trigger
            // a delayed navigation after the screen disappears or the app goes inactive.
        }
    }

    /// Continue and the timed animation share one completion gate, preventing two
    /// navigation callbacks if a tap arrives as the automatic sequence finishes.
    private func finish() {
        guard !hasFinished else { return }
        hasFinished = true
        onFinish()
    }
}

#Preview("Intro appearance") {
    IntroView(automaticallyAdvances: false, onFinish: {})
}
