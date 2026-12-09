import SwiftUI

/// A linear measure, 0...1, on a translucent track. The number it measures always stands beside it in text, so the
/// bar itself is hidden from VoiceOver.
struct MeterBar: View {
    private let value: Double
    private let tint: Color
    private let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(value: Double, tint: Color = Theme.jade, height: CGFloat = 6) {
        self.value = value
        self.tint = tint
        self.height = height
    }

    private var clamped: Double { min(max(value, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous).fill(Theme.track)
                Capsule(style: .continuous).fill(tint)
                    .frame(width: fillWidth(in: proxy.size.width))
                    .opacity(clamped > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .animation(Theme.progress(reduceMotion), value: clamped)
        .accessibilityHidden(true)
    }

    private func fillWidth(in width: CGFloat) -> CGFloat {
        let raw: CGFloat = width * CGFloat(clamped)
        return min(width, max(height, raw))
    }
}

/// One bar divided into parts in proportion to their share of the total. The legend beside it states the values.
struct SplitBar: View {
    /// One part of the bar.
    struct Part: Identifiable {
        let id: String
        let value: Double
        let tint: Color
    }

    private let parts: [Part]
    private let height: CGFloat
    private let gap: CGFloat = 2

    init(parts: [Part], height: CGFloat = 8) {
        self.parts = parts
        self.height = height
    }

    private var visibleParts: [Part] { parts.filter { $0.value > 0 } }

    private var total: Double {
        visibleParts.reduce(0) { sum, part in sum + part.value }
    }

    var body: some View {
        GeometryReader { proxy in
            bar(width: proxy.size.width)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func bar(width: CGFloat) -> some View {
        if total > 0 {
            HStack(spacing: gap) {
                ForEach(visibleParts) { part in
                    Rectangle()
                        .fill(part.tint)
                        .frame(width: partWidth(part, in: width))
                }
            }
            .frame(width: width, height: height, alignment: .leading)
            .background(Theme.track)
            .clipShape(Capsule(style: .continuous))
        }
    }

    private func partWidth(_ part: Part, in width: CGFloat) -> CGFloat {
        let gaps: CGFloat = gap * CGFloat(max(0, visibleParts.count - 1))
        let available: CGFloat = max(0, width - gaps)
        return available * CGFloat(part.value / total)
    }
}

/// One segment per planned set: completed, current, to come or skipped.
struct SetMeter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The state of one planned set.
    enum Step {
        case completed, current, upcoming, skipped
    }

    private let steps: [Step]

    init(steps: [Step]) {
        self.steps = steps
    }

    private var completedCount: Int {
        steps.filter { $0 == .completed }.count
    }

    private var valueText: String {
        let completed = String(format: L("Completed %1$lld of %2$lld"), Int64(completedCount), Int64(steps.count))
        guard let index = steps.firstIndex(of: .current) else { return completed }
        return completed + ". " + String(format: L("Set %lld in progress"), Int64(index + 1))
    }

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(Array(steps.enumerated()), id: \.offset) { item in
                segment(item.element)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: Theme.Layout.setMeterHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L("Set progress")))
        .accessibilityValue(Text(verbatim: valueText))
        .accessibilityIdentifier("training.setProgress")
    }

    @ViewBuilder
    private func segment(_ step: Step) -> some View {
        switch step {
        case .completed:
            Capsule(style: .continuous).fill(Theme.jade)
        case .current:
            if reduceMotion {
                Capsule(style: .continuous).fill(Theme.liftingProgressDark)
            } else {
                Capsule(style: .continuous).fill(Theme.liftingProgressLight)
                    .overlay {
                        Capsule(style: .continuous).fill(Theme.liftingProgressDark)
                            .phaseAnimator([false, true]) { fill, dark in
                                fill.opacity(dark ? 1 : 0)
                            } animation: { _ in Theme.liftingPulse }
                    }
            }
        case .upcoming:
            Capsule(style: .continuous).fill(Theme.track)
        case .skipped:
            Capsule(style: .continuous)
                .strokeBorder(Theme.inkTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        }
    }
}

/// Two to four totals in a row, each an eyebrow over a numeral, stacking into rows when they do not fit.
struct StatGroup: View {
    /// One total.
    struct Item: Identifiable {
        let id: String
        let label: String
        let value: String
    }

    private let items: [Item]

    init(_ items: [Item]) {
        self.items = items
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            stack
        }
        .foregroundStyle(Theme.ink)
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { item in
                if item.offset > 0 { Spacer(minLength: Theme.Space.m) }
                column(item.element, divided: item.offset > 0)
            }
        }
    }

    private func column(_ item: Item, divided: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Eyebrow(item.label)
            Numeral(item.value, role: .stat)
        }
        // Each column keeps its label and value together; the spacers share surplus width.
        // ViewThatFits can switch to the stack when the complete labels cannot fit.
        .fixedSize(horizontal: true, vertical: false)
        .padding(.leading, divided ? Theme.Space.m : 0)
        .overlay(alignment: .leading) {
            if divided {
                Rectangle().fill(Theme.hairline).frame(width: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            ForEach(items) { item in
                stackRow(item)
            }
        }
    }

    private func stackRow(_ item: Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Eyebrow(item.label)
            Spacer(minLength: Theme.Space.s)
            Numeral(item.value, role: .stat)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The seven days of the current week, marking training days and today.
struct WeekStrip: View {
    /// One day of the week.
    struct Day: Identifiable {
        let id: Date
        let letter: String
        let name: String
        let trained: Bool
        let isToday: Bool
    }

    private let days: [Day]

    init(days: [Day]) {
        self.days = days
    }

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(days) { day in
                cell(day)
            }
        }
    }

    private func cell(_ day: Day) -> some View {
        VStack(spacing: Theme.Space.xs) {
            mark(day)
                .frame(width: 24, height: 24)
            Text(verbatim: day.letter)
                .font(day.isToday ? Theme.Fonts.caption.weight(.bold) : Theme.Fonts.caption)
                .foregroundStyle(day.isToday ? Theme.jade : Theme.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(verbatim: day.name))
        .accessibilityValue(Text(verbatim: valueText(day)))
    }

    @ViewBuilder
    private func mark(_ day: Day) -> some View {
        if day.trained {
            Circle()
                .fill(Theme.jade)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                }
        } else if day.isToday {
            Circle().strokeBorder(Theme.jade, lineWidth: 1.5)
        } else {
            Circle().fill(Theme.track).frame(width: 8, height: 8)
        }
    }

    private func valueText(_ day: Day) -> String {
        let state: String = day.trained ? L("Trained") : L("No workout")
        return day.isToday ? state + ", " + L("Today") : state
    }
}
