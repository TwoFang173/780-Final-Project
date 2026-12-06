import SwiftUI

/// Small decorative lights that drift upward only while the intro is active.
struct IntroParticleField: View {
    let isActive: Bool
    @State private var startDate = Date()

    var body: some View {
        // TimelineView supplies animation times with a 1/30-second minimum interval.
        // SwiftUI controls actual delivery; pausing avoids decorative work when inactive.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { timeline in
            // Canvas draws the whole field in one view instead of maintaining dozens
            // of animated subviews. All positions are derived locally from elapsed time.
            Canvas { context, size in
                let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                let color = Color(red: 0.56, green: 0.90, blue: 0.84)

                for index in 0..<32 {
                    // Stable index-based variation prevents particles from randomly
                    // jumping when SwiftUI recomputes the view. No particle data is saved.
                    let seed = Double(index)
                    let speed = 0.055 + Double(index % 5) * 0.007
                    let progress = (elapsed * speed + seed * 0.093).truncatingRemainder(dividingBy: 1)
                    let horizontalPosition = (seed * 0.61803398875).truncatingRemainder(dividingBy: 1)
                    let x = size.width * CGFloat(horizontalPosition) + CGFloat(sin(elapsed * 0.3 + seed) * 16)
                    let y = size.height * CGFloat(1 - progress)
                    let diameter = CGFloat(2 + index % 4)
                    let rect = CGRect(x: x, y: y, width: diameter, height: diameter)

                    // Fading at the beginning/end hides the point where each particle
                    // wraps back to the bottom. A larger faint circle adds a soft halo.
                    let opacity = sin(progress * .pi) * 0.6
                    context.fill(
                        Path(ellipseIn: rect.insetBy(dx: -diameter, dy: -diameter)),
                        with: .color(color.opacity(opacity * 0.08))
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
                }
            }
        }
        // Decorative drawing must neither intercept Continue taps nor add dozens of
        // meaningless items to the accessibility reading order.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
