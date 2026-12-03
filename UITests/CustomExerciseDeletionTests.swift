import XCTest

final class CustomExerciseDeletionTests: XCTestCase {
    private let app = XCUIApplication()
    private let exerciseName = "Fictional cable press"

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset", "-interfaceLanguage", "en",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    func testUsedCustomExerciseBecomesDeletableAfterItsWorkoutIsRemoved() {
        tap("training.preset.chest-triceps")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.custom")
        let name = target("catalog.custom.name")
        name.tap()
        name.typeText(exerciseName)
        tap("catalog.custom.add")
        tap("training.weight")
        tap("training.weight.step.plus5")
        tap("training.entry.done")
        tap("training.startSet")
        tap("training.completeSet")
        tap("training.finish")
        tap("training.done")

        let recorded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        XCTAssertTrue(recorded.waitForExistence(timeout: 10))
        openTab(.train)
        // The suggestion from the first workout is sufficient to start the second.
        tap("training.start")
        tap("training.addExercise")
        let custom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'catalog.exercise.custom-'")).firstMatch
        XCTAssertTrue(custom.waitForExistence(timeout: 10))
        XCTAssertTrue(custom.label.contains(exerciseName))
        let customID = custom.identifier
        assertNoDeleteAfterSwipe(custom)
        assertNoDeleteAfterSwipe(target("catalog.exercise.barbell-bench-press"))

        app.navigationBars.buttons["Close"].tap()
        openTab(.history)
        recorded.swipeLeft()
        tapButton("Delete")
        tapButton("Delete workout")
        XCTAssertTrue(recorded.waitForNonExistence(timeout: 10))

        openTab(.train)
        tap("training.addExercise")
        searchForCustom()
        let unused = target(customID)
        unused.swipeLeft()
        tapButton("Delete")
        XCTAssertTrue(unused.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["No matching exercises"].waitForExistence(timeout: 10))

        app.terminate()
        app.launchArguments.removeAll { $0 == "-BoFitReset" }
        app.launch()
        tap("training.addExercise")
        XCTAssertTrue(target("catalog.exercise.barbell-bench-press").exists)
        searchForCustom()
        XCTAssertTrue(app.staticTexts["No matching exercises"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[customID].exists)
        tapButton("Clear search")
        tap("catalog.exercise.barbell-bench-press")
        XCTAssertTrue(target("training.startSet").isEnabled)
    }

    private func assertNoDeleteAfterSwipe(_ row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        row.swipeLeft()
        XCTAssertFalse(app.buttons["Delete"].exists, file: file, line: line)
        XCTAssertTrue(row.isHittable, file: file, line: line)
    }

    private func searchForCustom() {
        let search = target("catalog.search")
        search.tap()
        search.typeText(exerciseName)
    }

    private func openTab(_ tab: UITestTab) {
        let control = tab.control(in: app)
        XCTAssertTrue(control.waitForExistence(timeout: 10), "Missing tab \(tab)")
        control.tap()
    }

    private func tapButton(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing \(label)", file: file, line: line)
        button.tap()
    }

    private func target(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let item = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing \(id)", file: file, line: line)
        return item
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        target(id, file: file, line: line).tap()
    }
}
