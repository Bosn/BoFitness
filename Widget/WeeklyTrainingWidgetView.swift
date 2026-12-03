import SwiftUI
import WidgetKit

struct WeeklyWidgetStrings {
    let language: String
    let locale: Locale
    private let bundle: Bundle

    init(language: String) {
        self.language = Self.resolvedLanguage(language)
        locale = Locale(identifier: self.language)
        bundle = Bundle.main.path(forResource: self.language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    static func resolvedLanguage(_ preference: String) -> String {
        let supported = ["en", "zh-Hans", "ja", "ko"]
        if supported.contains(preference) { return preference }
        for identifier in Locale.preferredLanguages {
            let code = Locale(identifier: identifier).language.languageCode?.identifier
            if code == "zh" { return "zh-Hans" }
            if let code, supported.contains(code) { return code }
        }
        return "zh-Hans"
    }

    func text(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: "Localizable")
    }

    func workoutCount(_ count: Int) -> String {
        String(format: text(count == 1 ? "%lld workout" : "%lld workouts"), locale: locale, Int64(count))
    }

    func records(_ count: Int) -> String {
        count == 1 ? text("New weight record") : String(format: text("Latest of %lld records"), locale: locale, Int64(count))
    }

    func weight(_ kg: Double) -> String {
        kg.formatted(.number.locale(locale).precision(.significantDigits(1...17)).grouping(.never))
    }

    func elapsed(_ seconds: TimeInterval) -> String {
        let duration = Duration.seconds(max(0, seconds.rounded(.down)))
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3_600 ? .hourMinuteSecond : .minuteSecond
        return duration.formatted(.time(pattern: pattern).locale(locale))
    }

    func spokenElapsed(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(0, seconds.rounded(.down)))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(locale))
    }

    func weekRange(_ summary: WeeklyWidgetSummary, zone: TimeZone) -> String {
        guard let sunday = summary.days.last?.date else { return "" }
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.timeZone = zone
        formatter.dateTemplate = "MMMd"
        return formatter.string(from: summary.weekStart, to: sunday)
    }
}

struct WeeklyTrainingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsContainerBackground
    let entry: WeeklyTrainingEntry

    private let strings: WeeklyWidgetStrings

    init(entry: WeeklyTrainingEntry) {
        self.entry = entry
        strings = WeeklyWidgetStrings(language: entry.language)
    }

    private var medium: Bool { family == .systemMedium }

    private var scheme: ColorScheme {
        guard renderingMode == .fullColor, showsContainerBackground else { return systemScheme }
        switch entry.appearance {
        case "dark": return .dark
        case "light": return .light
        default: return systemScheme
        }
    }

    // WidgetKit extracts the container background separately from the content view.
    // Resolve both layers to the same palette before the host takes its snapshot.
    private func palette(_ token: Color) -> Color {
        guard renderingMode == .fullColor, showsContainerBackground else { return token }
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        return Color(cgColor: UIColor(token).resolvedColor(with: traits).cgColor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            header
            switch entry.content {
            case let .summary(summary):
                summaryBody(summary).privacySensitive()
            case .missing:
                unavailable(strings.text("Open BoFit to load your weekly training."))
            case .unavailable:
                unavailable(strings.text("Training data is unavailable. Open BoFit to refresh."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(palette(Theme.ink))
        .containerBackground(for: .widget) { palette(Theme.canvas) }
        .environment(\.colorScheme, scheme)
        .environment(\.locale, strings.locale)
        .widgetURL(URL(string: "bofit://insights/week"))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.xs) {
            Image(systemName: "dumbbell.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette(Theme.jade))
                .widgetAccentable()
                .accessibilityHidden(true)
            Text(verbatim: strings.text("This week"))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if medium, case let .summary(summary) = entry.content {
                Spacer(minLength: Theme.Space.s)
                Text(verbatim: strings.weekRange(summary, zone: entry.timeZone))
                    .font(.caption)
                    .foregroundStyle(palette(Theme.inkSecondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func summaryBody(_ summary: WeeklyWidgetSummary) -> some View {
        if medium {
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: Theme.Space.m) {
                metrics(summary)
                Spacer(minLength: 0)
                weekStrip(summary).frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
            if let record = summary.latestRecord { recordRow(record, count: summary.recordCount) }
        } else {
            Spacer(minLength: 0)
            metrics(summary)
            Spacer(minLength: 0)
            weekStrip(summary)
            if let record = summary.latestRecord {
                Spacer(minLength: 0)
                recordRow(record, count: summary.recordCount)
            }
        }
    }

    private func metrics(_ summary: WeeklyWidgetSummary) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs / 2) {
            Text(verbatim: strings.workoutCount(summary.workoutCount))
                .font(.system(medium ? .title2 : .title3, design: strings.language == "ko" ? .default : .serif, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: "clock").accessibilityHidden(true)
                Text(verbatim: strings.elapsed(summary.elapsedSeconds))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(palette(Theme.inkSecondary))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: strings.text("Total time")))
            .accessibilityValue(Text(verbatim: strings.spokenElapsed(summary.elapsedSeconds)))
        }
    }

    private func weekStrip(_ summary: WeeklyWidgetSummary) -> some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = entry.timeZone
        let style = Date.FormatStyle(locale: strings.locale, calendar: calendar, timeZone: entry.timeZone)
        return HStack(spacing: Theme.Space.xs / 2) {
            ForEach(summary.days, id: \.date) { day in
                let today = calendar.isDate(day.date, inSameDayAs: entry.date)
                VStack(spacing: Theme.Space.xs / 2) {
                    Text(verbatim: day.date.formatted(style.weekday(.narrow)))
                        .font(.caption2.weight(today ? .bold : .regular))
                        .underline(today)
                        .foregroundStyle(palette(today ? Theme.ink : Theme.inkSecondary))
                    Image(systemName: day.trained ? "checkmark.circle.fill" : "circle")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette(day.trained ? Theme.jade : Theme.inkTertiary))
                        .widgetAccentable(day.trained)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(Text(verbatim: day.date.formatted(style.weekday(.wide))))
                .accessibilityValue(Text(verbatim: [strings.text(day.trained ? "Trained" : "No workout"),
                                                     today ? strings.text("Today") : nil].compactMap { $0 }.joined(separator: ", ")))
            }
        }
    }

    private func recordRow(_ record: WeeklyWidgetRecord, count: Int) -> some View {
        let name = record.name(language: strings.language)
        let current = strings.weight(record.weightKg)
        let previous = strings.weight(record.previousKg)
        return Group {
            if medium {
                HStack(spacing: Theme.Space.xs) {
                    trophy
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: strings.records(count))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette(Theme.ember))
                        Text(verbatim: name)
                            .font(.caption.weight(.semibold))
                            .lineLimit(2)
                    }
                    Spacer(minLength: Theme.Space.xs)
                    HStack(spacing: Theme.Space.xs) {
                        Text(verbatim: previous).foregroundStyle(palette(Theme.inkSecondary))
                        Image(systemName: "arrow.right").font(.caption2)
                        Text(verbatim: current + " kg").fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.xs) {
                        trophy
                        Text(verbatim: name).fixedSize()
                        Spacer(minLength: 0)
                        Text(verbatim: current + " kg").monospacedDigit().fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: Theme.Space.xs) {
                            trophy
                            Text(verbatim: current + " kg").monospacedDigit()
                        }
                        Text(verbatim: name)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(verbatim: strings.records(count)))
        .accessibilityValue(Text(verbatim: String(format: strings.text("%1$@, %2$@ to %3$@ kilograms"),
                                                   locale: strings.locale, name, previous, current)))
    }

    private var trophy: some View {
        Image(systemName: "trophy.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette(Theme.ember))
            .widgetAccentable()
            .accessibilityHidden(true)
    }

    private func unavailable(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.forward.app")
                .font(.title3.weight(.medium))
                .foregroundStyle(palette(Theme.jade))
                .widgetAccentable()
                .accessibilityHidden(true)
            Text(verbatim: message)
                .font(.subheadline)
                .foregroundStyle(palette(Theme.inkSecondary))
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }
}
