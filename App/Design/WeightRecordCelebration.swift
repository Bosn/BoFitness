import SwiftUI

/// A brief record notice with a decorative firework burst for motion-enabled displays.
struct WeightRecordCelebration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()
    let load: String

    var body: some View {
        Pill(L("New weight record") + " · " + load, systemImage: "trophy.fill", tint: Theme.ember)
            .padding(Theme.Space.m)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.well))
            .overlay {
                if !reduceMotion { fireworks.accessibilityHidden(true) }
            }
            .padding(.top, Theme.Space.m)
            .accessibilityIdentifier("training.weightRecord")
    }

    private var fireworks: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startedAt)
            Canvas { context, size in
                drawBurst(in: context, size: size, elapsed: elapsed, x: 0.22, delay: 0)
                drawBurst(in: context, size: size, elapsed: elapsed, x: 0.78, delay: 0.18)
                drawBurst(in: context, size: size, elapsed: elapsed, x: 0.5, delay: 0.42)
            }
        }
        .frame(height: Theme.Layout.recordBurstHeight)
    }

    private func drawBurst(in context: GraphicsContext, size: CGSize, elapsed: TimeInterval,
                           x: CGFloat, delay: TimeInterval) {
        let progress = (elapsed - delay) / 0.9
        guard (0..<1).contains(progress) else { return }
        let colors = [Theme.ember, Theme.caution, Theme.jade]
        let phase = CGFloat(progress)
        let radius = size.height * 0.35 * (1 - (1 - phase) * (1 - phase))
        var sparks = context
        sparks.opacity = 1 - progress
        for index in 0..<12 {
            let angle = CGFloat(index) * .pi / 6 + x
            let distance = radius * (index.isMultiple(of: 2) ? 1 : 0.68)
            let point = CGPoint(x: x * size.width + cos(angle) * distance,
                                y: size.height * 0.42 + sin(angle) * distance + 18 * phase * phase)
            var trail = Path()
            trail.move(to: point)
            trail.addLine(to: CGPoint(x: point.x - 7 * cos(angle), y: point.y - 7 * sin(angle)))
            sparks.stroke(trail, with: .color(colors[index % colors.count]), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}
