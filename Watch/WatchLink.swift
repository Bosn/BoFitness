import AVFAudio
import SwiftUI
import WatchConnectivity
import WatchKit

/// The phone owns the durable log. The watch keeps a resumable local projection
/// and sends the entire unconfirmed tail on both the fast and deferred paths.
@MainActor
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var replica = WristReplica()
    @Published private(set) var reachable = false
    @Published var issue: String?
    @Published private(set) var celebration: WorkoutSet?
    @AppStorage("spokenRecords") var spokenRecords = true
    private let speech = AVSpeechSynthesizer()
    private let cache = URL.applicationSupportDirectory.appendingPathComponent("current-workout.json")
    private var active = false
    private var demo = false
    private(set) var shouldOfferRecording = true

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        if let phase = ProcessInfo.processInfo.environment["BOFIT_WATCH_DEMO"] {
            demo = true
            shouldOfferRecording = phase == "offer"
            loadExample(phase)
            return
        }
        #endif
        if let data = try? Data(contentsOf: cache), let saved = try? JSONDecoder().decode(WristReplica.self, from: data) {
            replica = saved
        }
        HealthRecording.shared.update(replica.visible)
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func foreground(_ visible: Bool) {
        active = visible
        if visible {
            if !demo, WCSession.default.activationState == .notActivated { WCSession.default.activate() }
            refresh()
            announceIfNeeded()
        } else {
            celebration = nil
        }
    }

    private func persist(_ value: WristReplica) throws {
        if !demo {
            try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: cache, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        replica = value
        if !demo { HealthRecording.shared.update(value.visible) }
    }

    func perform(_ action: WristAction) {
        do {
            var next = replica
            try next.enqueue(action, at: .now)
            try persist(next)
            if celebration?.weightKg != next.visible.record?.weightKg { celebration = nil }
            announceIfNeeded()
            #if targetEnvironment(simulator)
            if demo {
                var sample = next.visible
                sample.version += 1
                sample.receipt = next.pending.last?.id
                accept(sample)
                return
            }
            #endif
            refresh()
        } catch WorkoutError.invalidSet {
            issue = "Enter a weight first."
        } catch {
            issue = "Could not save. Try again."
        }
    }

    func refresh() {
        guard !demo else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        reachable = session.isReachable
        var packet = [String: Any]()
        if let batch = replica.batch, let bytes = try? JSONEncoder().encode(batch) {
            packet["batch"] = bytes
            // Each newer context includes any still-unacknowledged earlier commands.
            try? session.updateApplicationContext(packet)
        } else {
            packet["refresh"] = true
        }
        guard reachable else { return }
        session.sendMessage(packet, replyHandler: { [weak self] reply in
            self?.receive(reply)
        }, errorHandler: { [weak self] _ in
            DispatchQueue.main.async { self?.reachable = false }
        })
    }

    nonisolated private func receive(_ packet: [String: Any]) {
        DispatchQueue.main.async {
            if packet["retry"] as? Bool == true { self.issue = "Could not save. Try again." }
            guard let data = packet["workout"] as? Data,
                  let value = try? JSONDecoder().decode(WristWorkout.self, from: data) else { return }
            self.accept(value)
        }
    }

    private func accept(_ value: WristWorkout) {
        var next = replica
        let conflict = next.receive(value)
        do { try persist(next) } catch {
            issue = "Could not save. Try again."
            return
        }
        if conflict { issue = "iPhone changed this workout. Showing its latest result." }
        if celebration?.id != next.visible.record?.id || celebration?.weightKg != next.visible.record?.weightKg { celebration = nil }
        announceIfNeeded()
    }

    private func announceIfNeeded() {
        let state = replica.visible
        guard active, let record = state.record, let kg = record.weightKg,
              record.id == state.set?.id, state.set?.status == .resting,
              UserDefaults.standard.string(forKey: "lastRecord") != record.id.uuidString else { return }
        UserDefaults.standard.set(record.id.uuidString, forKey: "lastRecord")
        celebration = record
        WKInterfaceDevice.current().play(.success)
        if spokenRecords {
            let format = state.unit == .kg ? "New record! %@ kilograms." : "New record! %@ pounds."
            let value = state.unit.number(kg, locale: state.locale)
            let utterance = AVSpeechUtterance(string: String(format: state.text(format), value))
            let voices = ["zh-Hans": "zh-CN", "en": "en-US", "ja": "ja-JP", "ko": "ko-KR"]
            utterance.voice = AVSpeechSynthesisVoice(language: voices[state.language] ?? state.locale.identifier)
            speech.speak(utterance)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if self.celebration?.id == record.id { self.celebration = nil }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else {
            DispatchQueue.main.async { self.reachable = false }
            return
        }
        receive(session.receivedApplicationContext)
        DispatchQueue.main.async { self.refresh() }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) { DispatchQueue.main.async { self.refresh() } }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { receive(context) }

    #if targetEnvironment(simulator)
    private func loadExample(_ phase: String) {
        let language = ProcessInfo.processInfo.environment["BOFIT_WATCH_LANGUAGE"] ?? "en"
        let start = Date.now.addingTimeInterval(-180)
        var exercise = WorkoutExercise(exerciseID: "demo", startedAt: start,
                                       sets: (0..<4).map { _ in WorkoutSet(weightKg: 60) }, referenceWeight: nil)
        try? exercise.applySetAction(.start, at: start, bodyweight: false)
        try? exercise.applySetAction(.complete, at: start.addingTimeInterval(40), bodyweight: false)
        try? exercise.applySetAction(.next, at: start.addingTimeInterval(105), bodyweight: false)
        if phase == "record" {
            try? exercise.applySetAction(.weight(65), at: .now, bodyweight: false)
            try? exercise.applySetAction(.complete, at: .now, bodyweight: false)
        }
        if phase == "rest" { try? exercise.applySetAction(.complete, at: .now.addingTimeInterval(-38), bodyweight: false) }
        let names = ["zh-Hans": "杠铃卧推", "en": "Bench press", "ja": "ベンチプレス", "ko": "벤치 프레스"]
        _ = replica.receive(WristWorkout(version: 1, sessionID: UUID(), startedAt: start, exercise: exercise,
                                         name: names[language] ?? "Bench press", language: language,
                                         maximum: 60, record: phase == "record" ? exercise.currentSet : nil))
        reachable = true
    }
    #endif
}

extension WristWorkout {
    var locale: Locale { language.isEmpty ? .current : Locale(identifier: language) }

    func text(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: key, value: key, table: "Localizable")
    }

    func load(_ kg: Double) -> String { unit.number(kg, locale: locale) + " " + unit.rawValue }
}
