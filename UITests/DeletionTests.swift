import XCTest

/// Covers deleting a finished workout from History and discarding a workout in progress.
final class DeletionTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.terminate()
        app.launchArguments = [
            "-BoFitUITesting", "-BoFitReset", "-interfaceLanguage", "en",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    func testSwipeDeletesFinishedWorkoutFromHistory() {
        tap("training.preset.chest-triceps")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")
        tap("training.startSet")
        tap("training.completeSet")
        XCTAssertTrue(element("training.startNextSet").waitForExistence(timeout: 10))
        tap("training.finish")
        tap("training.done")

        openTab(.history)
        let row = historyRow()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The finished workout must appear in History.")
        row.swipeLeft()
        control("history.swipeDelete", label: "Delete").tap()
        control("history.delete.confirm", label: "Delete workout").tap()

        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "The deleted workout must leave History.")
        XCTAssertTrue(emptyHistory().waitForExistence(timeout: 10), "History must show its empty state.")
    }

    func testDiscardReturnsToReadyWithoutRecordingWorkout() {
        tap("training.preset.chest-triceps")
        tap("training.start")
        XCTAssertTrue(element("training.addExercise").waitForExistence(timeout: 10))
        control("training.more", label: "More").tap()
        control("training.discard", label: "Discard workout").tap()
        control("training.discard.confirm", label: "Discard workout").tap()

        let start = element("training.start")
        XCTAssertTrue(start.waitForExistence(timeout: 10), "Train must return to the ready state.")
        XCTAssertFalse(element("training.addExercise").exists)
        // The pre-workout form is empty again, so with no history nothing can start yet.
        XCTAssertFalse(start.isEnabled)

        openTab(.history)
        XCTAssertTrue(emptyHistory().waitForExistence(timeout: 10), "A discarded workout must not be recorded.")
        XCTAssertFalse(historyRow().exists)
    }

    // MARK: - Elements

    private func historyRow() -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
    }

    private func emptyHistory() -> XCUIElement {
        // EmptyState may expose its title alone or combined with its message.
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@", "No workouts yet", "No workouts yet,"
        )).firstMatch
    }

    /// A control found by identifier, or by its English label where the system host drops identifiers
    /// (swipe actions, menu items and confirmation dialogs).
    private func control(_ identifier: String, label: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let byIdentifier = element(identifier)
        if byIdentifier.waitForExistence(timeout: 5) { return byIdentifier }
        let byLabel = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(byLabel.waitForExistence(timeout: 10), "Missing \(identifier)", file: file, line: line)
        return byLabel
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openTab(_ tab: UITestTab, file: StaticString = #filePath, line: UInt = #line) {
        let control = tab.control(in: app)
        XCTAssertTrue(control.waitForExistence(timeout: 10), "Missing tab \(tab)", file: file, line: line)
        control.tap()
    }

    private func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "Missing \(identifier)", file: file, line: line)
        // Swipe inside the content, away from the system tab bar and home indicator.
        let scroll = app.scrollViews.firstMatch
        let surface = scroll.exists ? scroll : app!
        let top = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.28))
        let bottom = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.72))
        for _ in 0..<5 where !target.isHittable { bottom.press(forDuration: 0.06, thenDragTo: top) }
        for _ in 0..<5 where !target.isHittable { top.press(forDuration: 0.06, thenDragTo: bottom) }
        XCTAssertTrue(target.isHittable, "Unreachable \(identifier)", file: file, line: line)
        target.tap()
    }
}
