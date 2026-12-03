import XCTest

/// Walks the main screens against the fictional demo library and keeps a named screenshot of each.
/// The tour waits only for identifiers and never asserts on text, so wording changes cannot fail it.
final class ScreenshotTourTests: XCTestCase {
    private var app: XCUIApplication!
    private var prefix = "tour"

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        app?.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    func testEnglishLightFullTour() {
        launch(language: "en", appearance: "light")
        fullTour(includeLandscape: true)
    }

    func testSimplifiedChineseDarkFullTour() {
        launch(language: "zh-Hans", appearance: "dark")
        fullTour(includeLandscape: false)
    }

    func testJapaneseLightShortTour() {
        launch(language: "ja", appearance: "light")
        shortTour()
    }

    func testKoreanDarkShortTour() {
        launch(language: "ko", appearance: "dark")
        shortTour()
    }

    // MARK: - Tours

    private func fullTour(includeLandscape: Bool) {
        wait("training.start")
        shot(1, "train-ready")

        beginWorkout()
        shot(2, "workout-between-exercises")

        tap("training.addExercise")
        wait("catalog.search")
        shot(3, "exercise-picker")

        tapFirstExercise()
        wait("training.startSet")
        shot(4, "set-planned")

        tap("training.startSet")
        wait("training.completeSet")
        shot(5, "set-lifting")

        // Editing the lifting set keeps it lifting; only Complete set starts rest.
        tap("training.weight")
        wait("training.weight.input")
        // One step above the demo library's heaviest set makes this set a new personal best.
        tap("training.weight.step.plus5")
        shot(6, "weight-editor")

        tap("training.entry.done")
        wait("training.completeSet")
        tap("training.completeSet")
        wait("training.startNextSet")
        shot(7, "resting")

        if includeLandscape {
            XCUIDevice.shared.orientation = .landscapeLeft
            wait("training.startNextSet")
            shot(8, "resting-landscape")
            XCUIDevice.shared.orientation = .portrait
            wait("training.startNextSet")
        }

        tap("training.finish")
        wait("training.done")
        shot(9, "summary")

        tap("training.done")
        openTab(.insights)
        wait("dashboard.range.30")
        shot(10, "insights")

        scrollOnce()
        shot(11, "insights-scrolled")

        openTab(.history)
        let row = waitForHistoryRow()
        shot(12, "history")

        row.tap()
        wait("history.more")
        shot(13, "workout-details")

        openTab(.settings)
        wait("settings.dateRange")
        shot(14, "settings")
    }

    private func shortTour() {
        wait("training.start")
        shot(1, "train-ready")

        beginWorkout()
        tap("training.addExercise")
        wait("catalog.search")
        tapFirstExercise()
        tap("training.startSet")
        tap("training.completeSet")
        wait("training.startNextSet")
        shot(7, "resting")

        openTab(.insights)
        wait("dashboard.range.30")
        shot(10, "insights")

        openTab(.history)
        waitForHistoryRow()
        shot(12, "history")
    }

    // MARK: - Steps

    private func launch(language: String, appearance: String) {
        prefix = "\(language)-\(appearance)"
        app = XCUIApplication()
        app.launchArguments = [
            "-BoFitUITesting", "-BoFitReset", "-BoFitDemo",
            "-interfaceLanguage", language, "-appearance", appearance,
            "-AppleLanguages", "(\(language))"
        ]
        app.launch()
    }

    /// Starts with the suggested combination, or a default one when the demo library offers none.
    private func beginWorkout() {
        let start = wait("training.start")
        if !start.isEnabled { tap("training.preset.chest-triceps") }
        tap("training.start")
        wait("training.addExercise")
    }

    /// Picks whichever exercise the picker lists first; its order follows the suggested muscles.
    private func tapFirstExercise(file: StaticString = #filePath, line: UInt = #line) {
        let exercise = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'catalog.exercise.'")).firstMatch
        if !exercise.waitForExistence(timeout: 15) {
            shot(99, "missing-catalog-exercise")
            XCTFail("Missing a catalog exercise", file: file, line: line)
        }
        reveal(exercise, file: file, line: line)
        exercise.tap()
    }

    @discardableResult
    private func waitForHistoryRow(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        if !row.waitForExistence(timeout: 15) {
            shot(99, "missing-history-row")
            XCTFail("Missing a history row", file: file, line: line)
        }
        return row
    }

    private func openTab(_ tab: UITestTab, file: StaticString = #filePath, line: UInt = #line) {
        let control = tab.control(in: app)
        if !control.waitForExistence(timeout: 10) {
            shot(99, "missing-tab-\(tab)")
            XCTFail("Missing tab \(tab)", file: file, line: line)
            return
        }
        control.tap()
    }

    private func scrollOnce() {
        let scroll = app.scrollViews.firstMatch
        let surface = scroll.exists ? scroll : app!
        let top = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.28))
        let bottom = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.72))
        bottom.press(forDuration: 0.06, thenDragTo: top)
    }

    private func shot(_ number: Int, _ screen: String) {
        let index = number < 10 ? "0\(number)" : "\(number)"
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(prefix)-\(index)-\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Elements

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @discardableResult
    private func wait(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let target = element(identifier)
        if !target.waitForExistence(timeout: 15) {
            shot(99, "missing-\(identifier)")
            XCTFail("Missing \(identifier)", file: file, line: line)
        }
        return target
    }

    private func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let control = wait(identifier, file: file, line: line)
        reveal(control, file: file, line: line)
        control.tap()
    }

    private func reveal(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // Swipe inside the content, away from the system tab bar and home indicator.
        let scroll = app.scrollViews.firstMatch
        let surface = scroll.exists ? scroll : app!
        let top = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.28))
        let bottom = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.72))
        for _ in 0..<5 where !control.isHittable { bottom.press(forDuration: 0.06, thenDragTo: top) }
        for _ in 0..<5 where !control.isHittable { top.press(forDuration: 0.06, thenDragTo: bottom) }
        if !control.isHittable { shot(99, "unreachable-\(control.identifier)") }
        XCTAssertTrue(control.isHittable, "Unreachable \(control)", file: file, line: line)
    }
}
