import SwiftUI

/// Small decorative lights that drift upward only while the intro is active.
struct IntroParticleField: View {
    let isActive: Bool
    @State private var startDate = Date()

    var body: some View {
        // TimelineView supplies animation times with a 1/30-second minimum interval.
        // SwiftUI controls actual delivery; pausing avoids decorative work when inactive.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { timeline in
            // Only the intro owns a schedule. The dashboard uses the same Canvas
            // drawing at a fixed time, without starting this TimelineView.
            ParticleField(elapsed: max(0, timeline.date.timeIntervalSince(startDate)))
        }
        // Decorative drawing must neither intercept Continue taps nor add dozens of
        // meaningless items to the accessibility reading order.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
