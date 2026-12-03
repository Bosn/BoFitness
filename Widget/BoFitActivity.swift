import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BoFitWidgets: WidgetBundle {
    var body: some Widget {
        BoFitLiveActivity()
        WeeklyTrainingWidget()
    }
}

struct BoFitLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            let presentation = ActivityPresentation(context.state)
            HStack(spacing: Theme.Space.m) {
                Image(systemName: presentation.symbol)
                    .font(.title2)
                    .foregroundStyle(presentation.tint)
                    .frame(width: 40, height: 40)
                    .background(Theme.soft(presentation.tint), in: RoundedRectangle(cornerRadius: Theme.Radius.well))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: presentation.phaseLabel).font(.headline)
                    if let name = context.state.exerciseName {
                        Text(verbatim: name).font(.subheadline).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                ElapsedActivityTimer(state: context.state)
                    .font(.title2.weight(.semibold))
            }
            .padding(Theme.Space.l)
            .foregroundStyle(Theme.ink)
            .activityBackgroundTint(Theme.surface)
            .environment(\.locale, Locale(identifier: context.state.language))
        } dynamicIsland: { context in
            let presentation = ActivityPresentation(context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(verbatim: presentation.phaseLabel)
                    } icon: {
                        Image(systemName: presentation.symbol).foregroundStyle(presentation.tint)
                    }
                    .font(.headline)
                    .environment(\.colorScheme, .dark)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedActivityTimer(state: context.state).font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let name = context.state.exerciseName {
                        Text(verbatim: name).font(.caption).lineLimit(1)
                    }
                }
            } compactLeading: {
                presentation.islandIcon
            } compactTrailing: {
                ElapsedActivityTimer(state: context.state).font(.caption).frame(maxWidth: 46)
            } minimal: {
                presentation.islandIcon
            }
            .keylineTint(presentation.tint)
        }
    }
}

private struct ElapsedActivityTimer: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        Text(timerInterval: state.phaseStartedAt...Date.distantFuture, countsDown: false)
            .monospacedDigit()
            .lineLimit(1)
            .multilineTextAlignment(.trailing)
            .minimumScaleFactor(0.75)
            .environment(\.locale, Locale(identifier: state.language))
            .accessibilityLabel(Text(verbatim: ActivityPresentation(state).phaseLabel))
            .accessibilityValue(Text(timerInterval: state.phaseStartedAt...Date.distantFuture, countsDown: false))
    }
}

private struct ActivityPresentation {
    let phaseLabel: String
    let symbol: String
    let tint: Color

    var islandIcon: some View {
        Image(systemName: symbol)
            .foregroundStyle(tint)
            .environment(\.colorScheme, .dark)
            .accessibilityLabel(Text(verbatim: phaseLabel))
    }

    init(_ state: WorkoutActivityAttributes.ContentState) {
        let key: String
        switch state.phase {
        case .resting: (key, symbol, tint) = ("Rest elapsed", "pause.circle", Theme.rest)
        case .lifting: (key, symbol, tint) = ("Set elapsed", "dumbbell", Theme.jade)
        case .workout: (key, symbol, tint) = ("Workout elapsed", "timer", Theme.jade)
        }
        let localizedBundle = Bundle.main.path(forResource: state.language, ofType: "lproj").flatMap(Bundle.init(path:))
        phaseLabel = (localizedBundle ?? .main).localizedString(forKey: key, value: key, table: "Localizable")
    }
}
