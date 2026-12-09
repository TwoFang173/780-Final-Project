import SwiftUI

/// A single background definition keeps the intro, dashboard, and Help blues identical.
struct AppBackground: View {
    var showsParticles = false

    var body: some View {
        ZStack {
            // Native gradients supply the original intro colors and soft central glow
            // without a downloaded image, bitmap cache, or additional dependency.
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

            if showsParticles {
                // A fixed elapsed time draws a still frame of the intro's particles.
                // This path has no TimelineView, timer, or ongoing animation work.
                ParticleField(elapsed: 0)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
