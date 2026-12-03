import XCTest

final class SignedWeightTests: XCTestCase {
    func testAssistedPullUpCanBeRecordedWithMinus47Kilograms() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset",
                               "-interfaceLanguage", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }

        app.buttons["training.preset.back-biceps"].tap()
        app.buttons["training.start"].tap()
        app.buttons["training.addExercise"].tap()
        let search = app.textFields["catalog.search"]
        search.tap()
        search.typeText("Pull-up")
        let exercise = app.buttons["catalog.exercise.pull-up"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 8))
        exercise.tap()
        app.buttons["training.startSet"].tap()
        let weight = app.buttons["training.weight"]
        weight.tap()
        let sign = app.buttons["training.weight.sign"]
        XCTAssertTrue(sign.waitForExistence(timeout: 8))
        sign.tap()
        let input = app.textFields["training.weight.input"]
        input.typeText("47")
        let value = (input.value as? String)?.replacingOccurrences(of: "−", with: "-")
        XCTAssertEqual(value, "-47")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "signed-weight-editor"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["training.entry.done"].tap()
        let complete = app.buttons["training.completeSet"]
        XCTAssertTrue(complete.waitForExistence(timeout: 8))
        complete.tap()
        XCTAssertTrue(app.buttons["training.startNextSet"].waitForExistence(timeout: 8))
        XCTAssertTrue("\(weight.label) \(weight.value ?? "")".replacingOccurrences(of: "−", with: "-").contains("-47"))
    }
}
