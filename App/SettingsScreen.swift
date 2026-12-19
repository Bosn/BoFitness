import SwiftUI
import UniformTypeIdentifiers

private struct WorkoutFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsScreen: View {
    @EnvironmentObject private var store: WorkoutStore
    @AppStorage(AppLanguage.preferenceKey) private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(WeightUnit.preferenceKey) private var unit: WeightUnit = .kg
    @State private var export: PreparedExport?
    @State private var exportName = ""
    @State private var saving = false
    @State private var importing = false
    @State private var choosingDates = false
    @State private var selectedRange: ExportDateRange?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    pageTitle
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Theme.canvas)
                }
                Section {
                    Picker(L("Interface language"), selection: $language) {
                        Text(verbatim: L("Follow system")).tag("system")
                        Text(verbatim: "简体中文").tag("zh-Hans")
                        Text(verbatim: "English").tag("en")
                        Text(verbatim: "日本語").tag("ja")
                        Text(verbatim: "한국어").tag("ko")
                    }
                    Picker(L("Appearance"), selection: $appearance) {
                        Text(verbatim: L("Follow system")).tag("system")
                        Text(verbatim: L("Light")).tag("light")
                        Text(verbatim: L("Dark")).tag("dark")
                    }
                    Picker(L("Weight unit"), selection: $unit) {
                        ForEach(WeightUnit.allCases, id: \.self) { option in
                            Text(verbatim: option.title).tag(option)
                        }
                    }
                    .accessibilityIdentifier("settings.weightUnit")
                } header: { Text(verbatim: L("Preferences")) }.listRowBackground(Theme.surface)
                Section {
                    action("Export new workouts", icon: "square.and.arrow.up") { prepare(.incremental) }
                        .disabled(store.incrementalCount == 0)
                    action("Export all workouts", icon: "tray.full") { prepare(.full) }
                        .disabled(store.sessions.isEmpty)
                    action("Export date range", icon: "calendar") { choosingDates = true }
                        .disabled(store.sessions.isEmpty)
                        .accessibilityIdentifier("settings.dateRange")
                    action("Import workout file", icon: "square.and.arrow.down") { importing = true }
                } header: { Text(verbatim: L("Workout files")) } footer: {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(verbatim: String(format: L("Workouts ready for incremental export: %lld"), Int64(store.incrementalCount)))
                        Text(verbatim: L("Full exports include your latest notes and corrections. Files are saved as JSON."))
                    }
                }
                .listRowBackground(Theme.surface)
                aboutSection
            }
            .scrollContentBackground(.hidden).background(Theme.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $choosingDates, onDismiss: {
                if let selectedRange {
                    prepare(.dateRange, range: selectedRange)
                    self.selectedRange = nil
                }
            }) {
                ExportRangePicker { range in
                    selectedRange = range
                    choosingDates = false
                }
            }
            .fileExporter(isPresented: $saving, document: export.map { WorkoutFile($0.data) },
                          contentType: .json, defaultFilename: exportName) { result in
                defer { export = nil }
                switch result {
                case .success:
                    if let export, store.confirmExport(export) {
                        message = String(format: L("Exported workouts: %lld"), Int64(export.sessionIDs.count))
                    }
                case let .failure(error):
                    if !isUserCancellation(error) { message = L("The file could not be saved. You can retry the export.") }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let summary = try store.importData(Data(contentsOf: url))
                    message = String(format: L("Imported: %lld · Updated: %lld · Unchanged: %lld"),
                                     Int64(summary.inserted), Int64(summary.updated), Int64(summary.skipped))
                } catch {
                    if !isUserCancellation(error), store.lastError == nil {
                        message = (error as? WorkoutError).map(errorText) ?? L("This file could not be opened.")
                    }
                }
            }
            .alert(L("Workout files"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(L("OK")) { message = nil }
            } message: { Text(verbatim: message ?? "") }
        }
    }

    private var pageTitle: some View {
        Text(verbatim: L("Settings"))
            .font(Theme.Fonts.display)
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("page.title")
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Describe which data is shared with a paired companion.
    private var aboutSection: some View {
        Section {
            LabeledContent(L("Version"), value: appVersion)
                .accessibilityIdentifier("settings.version")
        } header: {
            Text(verbatim: L("About"))
        } footer: {
            Text(verbatim: L("BoFit works offline. This iPhone stores your log and shares the current exercise with your paired Apple Watch.") + " " + L("Optional Apple Watch recordings save a strength workout to Apple Health. Heart rate and energy stay out of BoFit exports."))
        }
        .listRowBackground(Theme.surface)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private func action(_ title: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label { Text(verbatim: L(title)) } icon: { Image(systemName: icon) }
        }
    }

    private func prepare(_ mode: ExportMode, range: ExportDateRange? = nil) {
        do {
            export = try store.prepareExport(mode, range: range)
            let date = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
            exportName = "BoFit-\(mode.rawValue)-\(date)"
            saving = true
        } catch {
            message = (error as? WorkoutError).map(errorText) ?? L("The file could not be saved. You can retry the export.")
        }
    }

    private func isUserCancellation(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError
    }
}

private struct ExportRangePicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let onSelect: (ExportDateRange) -> Void

    private let zone = TimeZone.current
    @State private var start = Calendar.current.date(byAdding: .day, value: -29, to: .now) ?? .now
    @State private var end = Date.now

    var body: some View {
        let range = ExportDateRange(start: start, end: end, timeZone: zone)
        let count = store.sessions.filter { range.contains($0.startedAt) }.count
        NavigationStack {
            Form {
                Section {
                    DatePicker(L("Start date"), selection: $start, displayedComponents: .date)
                        .accessibilityIdentifier("export.startDate")
                        .onChange(of: start) { _, newValue in
                            if Calendar.current.compare(newValue, to: end, toGranularity: .day) == .orderedDescending {
                                end = newValue
                            }
                        }
                    DatePicker(L("End date"), selection: $end, in: Calendar.current.startOfDay(for: start)..., displayedComponents: .date)
                        .accessibilityIdentifier("export.endDate")
                } footer: {
                    Text(verbatim: String(format: L("Both dates are included, based on when each workout started in %@."), zone.identifier))
                }
                Section {
                    LabeledContent(L("Matching workouts"), value: String(count))
                    Button(L("Save JSON file")) { onSelect(range) }
                        .disabled(count == 0)
                        .accessibilityIdentifier("export.saveRange")
                } footer: {
                    Text(verbatim: L("Previously exported workouts are included. Saving marks these workouts as exported."))
                }
            }
            .scrollContentBackground(.hidden).background(Theme.canvas)
            .navigationTitle(L("Export date range"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
            }
        }
    }
}
