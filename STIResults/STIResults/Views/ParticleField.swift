import SwiftUI

/// Draws one decorative frame; the caller chooses a fixed or advancing elapsed time.
struct ParticleField: View {
    let elapsed: TimeInterval

    var body: some View {
        // Canvas draws the field in one view. Keeping drawing separate from scheduling
        // lets dashboard/Help reuse the intro's lights without running an animation.
        Canvas { context, size in
            let color = Color(red: 0.56, green: 0.90, blue: 0.84)

            for index in 0..<32 {
                // Index-based positions stay stable across view updates and adapt to
                // the available size without randomness or persisted particle data.
                let seed = Double(index)
                let speed = 0.055 + Double(index % 5) * 0.007
                let progress = (elapsed * speed + seed * 0.093).truncatingRemainder(dividingBy: 1)
                let horizontalPosition = (seed * 0.61803398875).truncatingRemainder(dividingBy: 1)
                let x = size.width * CGFloat(horizontalPosition) + CGFloat(sin(elapsed * 0.3 + seed) * 16)
                let y = size.height * CGFloat(1 - progress)
                let diameter = CGFloat(2 + index % 4)
                let rect = CGRect(x: x, y: y, width: diameter, height: diameter)

                // Fade the top/bottom boundaries to hide wrapping in animated use;
                // the same faint halo softens the stationary dashboard decoration.
                let opacity = sin(progress * .pi) * 0.6
                context.fill(
                    Path(ellipseIn: rect.insetBy(dx: -diameter, dy: -diameter)),
                    with: .color(color.opacity(opacity * 0.08))
                )
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
            }
        }
        // Decoration must not block controls or add items to VoiceOver's reading order.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
