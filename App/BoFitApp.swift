import SwiftUI

@main
struct BoFitApp: App {
    private let watch: PhoneWatchLink?
    @StateObject private var store: WorkoutStore
    @AppStorage(AppLanguage.preferenceKey) private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(WeightUnit.preferenceKey) private var unit: WeightUnit = .kg

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-BoFitUITesting") {
            watch = nil
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BoFitUITesting", isDirectory: true)
            if arguments.contains("-BoFitReset") {
                try? FileManager.default.removeItem(at: directory)
                UserDefaults.standard.removeObject(forKey: WeightUnit.preferenceKey)
            }
            if arguments.contains("-BoFitDemo"), let demo = try? DemoLibrary.data(now: Date()) {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try? demo.write(to: directory.appendingPathComponent("library.json"), options: .atomic)
            }
            _store = StateObject(wrappedValue: WorkoutStore(directory: directory))
        } else {
            let store = WorkoutStore()
            _store = StateObject(wrappedValue: store)
            watch = PhoneWatchLink(store: store)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .modifier(ProvisioningReminder())
                .onChange(of: [unit.rawValue, language]) { _, _ in watch?.publish() }
                .modifier(WorkoutLiveActivitySync(store: store, language: AppLanguage.resolvedCode))
                .modifier(WeeklyWidgetSync(store: store, language: language, appearance: appearance, unit: unit))
                .environment(\.weightUnit, unit)
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: language == "system" ? AppLanguage.resolvedCode : language))
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .tint(Theme.jade)
                .foregroundStyle(Theme.ink)
        }
    }
}

private enum AppTab { case train, dashboard, history, settings }

private struct RootTabs: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.locale) private var locale
    @Environment(\.weightUnit) private var unit
    @Environment(\.scenePhase) private var scene
    @State private var presentedSet: UUID?
    @State private var record: WeightRecordCelebration.Event?
    @State private var tab: AppTab = .train
    @State private var insightsRange: InsightsRange = .thirty

    var body: some View {
        TabView(selection: $tab) {
            TrainingScreen(onFinished: { tab = .history })
                .tabItem { Label(L("Train"), systemImage: "figure.strengthtraining.traditional").accessibilityIdentifier("tab.train") }.tag(AppTab.train)
            DashboardScreen(range: $insightsRange)
                .tabItem { Label(L("Insights"), systemImage: "chart.xyaxis.line").accessibilityIdentifier("tab.dashboard") }.tag(AppTab.dashboard)
            HistoryScreen()
                .tabItem { Label(L("History"), systemImage: "clock.arrow.circlepath").accessibilityIdentifier("tab.history") }.tag(AppTab.history)
            SettingsScreen()
                .tabItem { Label(L("Settings"), systemImage: "gearshape").accessibilityIdentifier("tab.settings") }.tag(AppTab.settings)
        }
        .id(locale.identifier)
        .overlay {
            if let record {
                WeightRecordCelebration(event: record)
                    .id(record.id)
                    .allowsHitTesting(false)
                    .task {
                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                        if self.record?.id == record.id { self.record = nil }
                    }
            }
        }
        .onChange(of: tab) { _, _ in record = nil }
        .onChange(of: store.active?.currentExercise?.currentSet?.id) { _, id in
            if record?.id != id { record = nil }
        }
        .onChange(of: store.latestRecord) { _, _ in presentRecord() }
        .onChange(of: scene) { _, phase in
            if phase == .active { presentRecord() }
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "bofit", url.host?.lowercased() == "insights", url.path == "/week" else { return }
            insightsRange = .week
            tab = .dashboard
        }
        .alert(L("BoFit could not complete this action"), isPresented: Binding(
            get: { store.lastError != nil }, set: { if !$0 { store.clearError() } }
        )) {
            Button(L("OK")) { store.clearError() }
        } message: {
            if let error = store.lastError { Text(verbatim: errorText(error)) }
        }
    }

    private func presentRecord() {
        guard let set = store.latestRecord, let kg = set.weightKg,
              set.id == store.active?.currentExercise?.currentSet?.id else {
            record = nil
            return
        }
        guard scene == .active, presentedSet != set.id else { return }
        presentedSet = set.id
        let event = WeightRecordCelebration.Event(id: set.id, load: unit.load(kg))
        record = event
        AccessibilityNotification.Announcement(event.title).post()
    }
}

func errorText(_ error: WorkoutError) -> String {
    switch error {
    case .storage: return L("Your records could not be read or saved. Check available storage and try again.")
    case .invalidAction: return L("This action is unavailable in the current workout phase.")
    case .invalidSet: return L("Enter valid reps and the actual weight before continuing.")
    case .invalidImport: return L("This file contains incomplete or inconsistent workout records.")
    case .unsupportedVersion: return L("This file uses an unsupported BoFit format version.")
    case .invalidDateRange: return L("Choose an end date on or after the start date.")
    case .invalidName: return L("Enter an exercise name.")
    }
}
