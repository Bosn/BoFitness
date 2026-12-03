import XCTest

/// Completed sets can be corrected during and after a workout without touching the workout's phase.
final class SetCorrectionTests: XCTestCase {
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

    func testCorrectingCompletedSetsKeepsThePhaseAndReachesHistory() {
        tap("training.preset.chest-triceps")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")
        tap("training.reps")
        tap("training.reps.12")
        tap("training.startSet")
        tap("training.completeSet")
        tap("training.startNextSet")
        XCTAssertEqual(element("training.reps").value as? String, "12")
        tap("training.completeSet")
        XCTAssertTrue(element("training.startNextSet").waitForExistence(timeout: 5))

        // Correct the first set while the second one rests.
        tap("training.plan.set.1")
        control("set.correct.reps", label: "Correct reps").tap()
        tap("training.reps.8")
        XCTAssertTrue(element("training.startNextSet").waitForExistence(timeout: 5))
        XCTAssertTrue(label("training.plan.set.1").contains("× 8"), label("training.plan.set.1"))
        XCTAssertEqual(element("training.reps").value as? String, "12")

        tap("training.plan.set.1")
        control("set.correct.weight", label: "Correct weight").tap()
        let weight = element("training.weight.input")
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        let previous = weight.value as? String ?? ""
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        weight.typeText("40")
        tap("training.entry.done")
        XCTAssertTrue(element("training.startNextSet").waitForExistence(timeout: 5))
        XCTAssertTrue(label("training.plan.set.1").contains("40 kg × 8"), label("training.plan.set.1"))
        capture("Set plan after correction")

        // A finished exercise in the same workout.
        tap("training.finishExercise")
        tap("training.finished.barbell-bench-press.set.2")
        control("set.correct.reps", label: "Correct reps").tap()
        tap("training.reps.10")
        XCTAssertTrue(label("training.finished.barbell-bench-press.set.2").contains("× 10"),
                      label("training.finished.barbell-bench-press.set.2"))
        capture("Finished exercise after correction")

        // iOS 27 minimizes the navigation bar while the workout scrolls. Scroll back to the top, as a lifter
        // would, so the Finish workout toolbar action is visible again on every supported display.
        scrollToTop()
        tap("training.finish")
        tap("training.done")

        // A finished workout in History.
        UITestTab.history.control(in: app).tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(label("history.set.barbell-bench-press.1").contains("40 kg × 8"),
                      label("history.set.barbell-bench-press.1"))
        tap("history.set.barbell-bench-press.2")
        control("set.correct.reps", label: "Correct reps").tap()
        tap("training.reps.6")
        XCTAssertTrue(label("history.set.barbell-bench-press.2").contains("× 6"),
                      label("history.set.barbell-bench-press.2"))
        capture("History after correction")
    }

    private func scrollToTop() {
        let scroll = app.scrollViews.firstMatch
        guard scroll.exists else { return }
        let top = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.15))
        let bottom = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.85))
        for _ in 0..<6 { top.press(forDuration: 0.06, thenDragTo: bottom) }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A control found by identifier, or by its English label where the system host drops identifiers on menu items.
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

    private func label(_ identifier: String) -> String {
        let control = element(identifier)
        XCTAssertTrue(control.waitForExistence(timeout: 5), "Missing \(identifier)")
        return control.label
    }

    private func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let control = element(identifier)
        reveal(control, file: file, line: line)
        control.tap()
    }

    private func reveal(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.waitForExistence(timeout: 5), "Missing \(control)", file: file, line: line)
        let scroll = app.scrollViews.firstMatch
        let surface = scroll.exists ? scroll : app!
        let top = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.28))
        let bottom = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.72))
        for _ in 0..<5 where !control.isHittable { bottom.press(forDuration: 0.06, thenDragTo: top) }
        for _ in 0..<5 where !control.isHittable { top.press(forDuration: 0.06, thenDragTo: bottom) }
        XCTAssertTrue(control.isHittable, "Unreachable \(control)", file: file, line: line)
    }
}
