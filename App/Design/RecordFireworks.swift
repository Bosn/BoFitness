import SwiftUI

/// Render bursts in the available window on both iPhone and Apple Watch.
struct RecordFireworks: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startedAt)
            Canvas { context, size in
                for burst in Self.bursts {
                    draw(burst, elapsed: elapsed, in: context, size: size)
                }
            }
        }
    }

    private struct Burst {
        let x, y: CGFloat
        let delay: TimeInterval
    }

    private static let bursts = [
        Burst(x: 0.24, y: 0.22, delay: 0), Burst(x: 0.78, y: 0.31, delay: 0.14),
        Burst(x: 0.48, y: 0.56, delay: 0.28), Burst(x: 0.15, y: 0.75, delay: 0.5),
        Burst(x: 0.82, y: 0.8, delay: 0.62), Burst(x: 0.55, y: 0.15, delay: 0.88),
        Burst(x: 0.18, y: 0.45, delay: 1.08), Burst(x: 0.84, y: 0.53, delay: 1.22),
        Burst(x: 0.46, y: 0.74, delay: 1.45)
    ]

    private func draw(_ burst: Burst, elapsed: TimeInterval, in context: GraphicsContext, size: CGSize) {
        let progress = (elapsed - burst.delay) / 1.35
        guard (0..<1).contains(progress) else { return }
        let phase = CGFloat(progress)
        let scale = min(size.width, size.height)
        let remaining = 1 - phase
        let radius = scale * 0.34 * (1 - remaining * remaining * remaining)
        let colors = [Theme.ember, Theme.caution, Theme.jade]
        var sparks = context
        sparks.opacity = 1 - progress * progress
        for index in 0..<32 {
            let angle = CGFloat(index) * .pi / 16 + burst.x
            let distance = radius * (index.isMultiple(of: 2) ? 1 : 0.64)
            let dx = cos(angle), dy = sin(angle)
            let fall = scale * 0.18 * phase * phase
            let point = CGPoint(x: burst.x * size.width + dx * distance,
                                y: burst.y * size.height + dy * distance + fall)
            let length = Theme.Space.l * (1 - phase)
            var trail = Path()
            trail.move(to: point)
            trail.addLine(to: CGPoint(x: point.x - dx * length, y: point.y - dy * length - fall * 0.12))
            sparks.stroke(trail, with: .color(colors[index % colors.count]),
                          style: StrokeStyle(lineWidth: Theme.Layout.sparkWidth, lineCap: .round))
        }
    }
}
