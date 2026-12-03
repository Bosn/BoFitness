import SwiftUI

/// The muscles a workout trained, such as "Chest + Triceps".
func muscleTitle(_ session: WorkoutSession) -> String {
    TrainingLabels.muscles(session.pre.muscles)
}

func setCountText(_ count: Int) -> String {
    count == 1 ? L("1 set") : String(format: L("%lld sets"), Int64(count))
}

func repCountText(_ count: Int) -> String {
    count == 1 ? L("1 rep") : String(format: L("%lld reps"), Int64(count))
}

/// A workout phase, with the name, symbol and color it keeps everywhere it appears.
enum Phase {
    case preparation, lifting, resting

    /// The phase a set in `status` is in; no set, a planned, completed or skipped set means preparation.
    init(_ status: SetStatus?) {
        switch status {
        case .some(.lifting): self = .lifting
        case .some(.resting): self = .resting
        default: self = .preparation
        }
    }

    var name: String {
        switch self {
        case .preparation: return L("Preparation")
        case .lifting: return L("Lifting")
        case .resting: return L("Resting")
        }
    }

    var symbol: String {
        switch self {
        case .preparation: return "figure.stand"
        case .lifting: return "figure.strengthtraining.traditional"
        case .resting: return "timer"
        }
    }

    var tint: Color {
        switch self {
        case .preparation: return Theme.inkSecondary
        case .lifting: return Theme.jade
        case .resting: return Theme.rest
        }
    }
}

/// The time of a workout or an exercise divided into exertion, rest and preparation: one bar and a legend.
struct TimeSplit: View {
    private let timing: WorkoutTiming

    init(timing: WorkoutTiming) {
        self.timing = timing
    }

    /// One phase of the legend.
    private struct Row: Identifiable {
        let id: String
        let name: String
        let value: TimeInterval
        let tint: Color
    }

    private var rows: [Row] {
        [
            Row(id: "exertion", name: L("Exertion"), value: timing.exertion, tint: Theme.jade),
            Row(id: "rest", name: L("Rest"), value: timing.rest, tint: Theme.rest),
            Row(id: "preparation", name: L("Preparation"), value: timing.preparation, tint: Theme.inkSecondary)
        ]
    }

    private var parts: [SplitBar.Part] {
        rows.map { row in SplitBar.Part(id: row.id, value: row.value, tint: row.tint) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if timing.elapsed > 0 {
                SplitBar(parts: parts)
            }
            ForEach(rows) { row in
                legend(row)
            }
        }
    }

    private func legend(_ row: Row) -> some View {
        HStack(spacing: Theme.Space.s) {
            Circle()
                .fill(row.tint)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(verbatim: row.name)
            Spacer(minLength: Theme.Space.s)
            Text(verbatim: TrainingClock.text(row.value))
                .monospacedDigit()
        }
        .font(Theme.Fonts.callout)
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .combine)
    }
}
