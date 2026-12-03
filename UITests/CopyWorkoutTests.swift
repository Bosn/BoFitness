import XCTest

final class CopyWorkoutTests: XCTestCase {
    func testCopyActionsFromSummaryAndDetails() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset",
                               "-interfaceLanguage", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }

        func reveal(_ control: XCUIElement) {
            XCTAssertTrue(control.waitForExistence(timeout: 10))
            let scroll = app.scrollViews.firstMatch
            let top = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.25))
            let bottom = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.72))
            for _ in 0..<5 where !control.isHittable { bottom.press(forDuration: 0.06, thenDragTo: top) }
            XCTAssertTrue(control.isHittable)
        }

        app.buttons["training.preset.chest-triceps"].tap()
        app.buttons["training.start"].tap()
        app.buttons["training.finish"].tap()
        let copy = app.buttons["workout.copy"]
        reveal(copy)
        copy.tap()
        XCTAssertEqual(copy.label, "Workout copied")
        let summaryImage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        summaryImage.name = "copy-workout-summary"
        summaryImage.lifetime = .keepAlways
        add(summaryImage)

        app.terminate()
        app.launchArguments.removeAll { $0 == "-BoFitReset" }
        app.launch()
        let done = app.buttons["training.done"]
        reveal(done)
        done.tap()

        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "history.session.")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        reveal(copy)
        XCTAssertEqual(copy.label, "Copy this workout")
        copy.tap()
        XCTAssertEqual(copy.label, "Workout copied")
        let detailImage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        detailImage.name = "copy-workout-details"
        detailImage.lifetime = .keepAlways
        add(detailImage)
    }
}
