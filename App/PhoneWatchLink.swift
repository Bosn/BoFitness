import Combine
import WatchConnectivity

/// Activate on process launch, including a background launch for a watch message.
final class PhoneWatchLink: NSObject, WCSessionDelegate {
    private let store: WorkoutStore
    private var changes: AnyCancellable?

    init(store: WorkoutStore) {
        self.store = store
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        // @Published sends before assignment. Read the committed state on the next main turn.
        changes = store.$state.map(\.watchVersion).removeDuplicates().dropFirst().map { _ in () }
            .merge(with: store.$weightEditorSetID.dropFirst().filter { $0 == nil }.map { _ in () })
            .receive(on: DispatchQueue.main).sink { [weak self] _ in self?.publish() }
    }

    private func snapshot() -> [String: Any] {
        let active = store.active
        let exercise = active?.currentExercise
        let definition = exercise.flatMap { store.definition(id: $0.exerciseID) }
        let language = AppLanguage.resolvedCode
        let unit = UserDefaults.standard.string(forKey: WeightUnit.preferenceKey).flatMap(WeightUnit.init(rawValue:)) ?? .kg
        let state = WristWorkout(version: store.state.watchVersion, receipt: store.state.watchReceipt,
                                 sessionID: active?.id, startedAt: active?.startedAt, exercise: exercise,
                                 name: definition?.name(language: language) ?? "",
                                 bodyweight: definition?.convention == .bodyweight, unit: unit, language: language,
                                 maximum: exercise.flatMap { store.workingMaximum(exerciseID: $0.exerciseID,
                                                                                excluding: $0.currentSet?.id) },
                                 record: store.latestRecord, lastDiscardedWorkout: store.state.lastDiscardedWorkout)
        guard let data = try? JSONEncoder().encode(state) else { return [:] }
        return ["workout": data]
    }

    func publish() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let message = snapshot()
        if session.applicationContext["workout"] as? Data != message["workout"] as? Data {
            try? session.updateApplicationContext(message)
        }
        if session.isReachable { session.sendMessage(message, replyHandler: nil) }
    }

    private func handle(_ message: [String: Any], reply: (([String: Any]) -> Void)? = nil) {
        DispatchQueue.main.async {
            if let data = message["batch"] as? Data {
                do {
                    let batch = try JSONDecoder().decode(WristBatch.self, from: data)
                    try self.store.receiveWatch(batch)
                } catch {
                    reply?(["retry": true])
                    return
                }
                if reply == nil { self.publish() }
            }
            reply?(self.snapshot())
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        handle(message, reply: replyHandler)
    }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handle(applicationContext)
    }
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        DispatchQueue.main.async { self.publish() }
    }
    func sessionWatchStateDidChange(_ session: WCSession) { DispatchQueue.main.async { self.publish() } }
    func sessionReachabilityDidChange(_ session: WCSession) { DispatchQueue.main.async { self.publish() } }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
