import SwiftUI
import WidgetKit

/// The workout library remains authoritative. Publish a derived snapshot only
/// after history changes, when presentation preferences change, or on reconciliation.
struct WeeklyWidgetSync: ViewModifier {
    let store: WorkoutStore
    let language: String
    let appearance: String
    let unit: WeightUnit
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { publish(refreshPresentation: true) }
            .onReceive(store.finishedWorkoutsDidChange) { publish() }
            .onChange(of: [language, appearance, unit.rawValue]) { _, _ in publish() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { publish() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                publish(refreshPresentation: true)
            }
    }

    private func publish(refreshPresentation: Bool = false) {
        // Ordinary UI-test fixtures never replace the widget for a normal installation.
        guard !ProcessInfo.processInfo.arguments.contains("-BoFitUITesting") else { return }
        if store.unreadable {
            if case .missing = WeeklyWidgetStorage.read() { return }
            if WeeklyWidgetStorage.remove() { WidgetCenter.shared.reloadTimelines(ofKind: WeeklyWidgetStorage.kind) }
            return
        }
        let snapshot = WeeklyWidgetSnapshot(data: store.weeklyWidgetData(), language: language, appearance: appearance, unit: unit)
        if case let .snapshot(previous) = WeeklyWidgetStorage.read(), previous == snapshot {
            // The same absolute timestamps can fall in a different local week after travel.
            if refreshPresentation { WidgetCenter.shared.reloadTimelines(ofKind: WeeklyWidgetStorage.kind) }
            return
        }
        if WeeklyWidgetStorage.write(snapshot) { WidgetCenter.shared.reloadTimelines(ofKind: WeeklyWidgetStorage.kind) }
    }
}
