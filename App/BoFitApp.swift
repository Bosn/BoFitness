import SwiftUI

@main
struct BoFitApp: App {
    @StateObject private var store: WorkoutStore
    @AppStorage(AppLanguage.preferenceKey) private var language = "system"
    @AppStorage("appearance") private var appearance = "system"

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-BoFitUITesting") {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BoFitUITesting", isDirectory: true)
            if arguments.contains("-BoFitReset") { try? FileManager.default.removeItem(at: directory) }
            if arguments.contains("-BoFitDemo"), let demo = try? DemoLibrary.data(now: Date()) {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try? demo.write(to: directory.appendingPathComponent("library.json"), options: .atomic)
            }
            _store = StateObject(wrappedValue: WorkoutStore(directory: directory))
        } else {
            _store = StateObject(wrappedValue: WorkoutStore())
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .modifier(ProvisioningReminder())
                .modifier(WorkoutLiveActivitySync(store: store, language: AppLanguage.resolvedCode))
                .modifier(WeeklyWidgetSync(store: store, language: language, appearance: appearance))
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
