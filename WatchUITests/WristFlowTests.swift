import XCTest

final class WristFlowTests: XCTestCase {
    private let app = XCUIApplication()

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCrownLoadRepsRestNextAndFinish() {
        continueAfterFailure = false
        app.launchEnvironment["BOFIT_WATCH_DEMO"] = "lifting"
        app.launchEnvironment["BOFIT_WATCH_LANGUAGE"] = "en"
        app.launch()
        let load = app.buttons["watch.weight"]
        XCTAssertTrue(load.waitForExistence(timeout: 10))
        // During a cold simulator launch the element tree can appear under the boot screen.
        let clock = app.staticTexts["watch.clock"]
        let ticking = NSPredicate(format: "label != %@", clock.label)
        expectation(for: ticking, evaluatedWith: clock)
        waitForExpectations(timeout: 6)
        XCTAssertTrue(load.isHittable)
        capture("lifting")
        load.tap()
        let value = app.staticTexts["watch.editor.value"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        app.buttons["Increase"].tap()
        XCTAssertEqual(value.label, "60.5 kg")
        capture("load")
        app.buttons["Done"].tap()
        app.buttons["watch.reps"].tap()
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.25)
        XCTAssertNotEqual(value.label, "12")
        let reps = value.label
        capture("reps")
        app.buttons["Done"].tap()
        app.buttons["watch.primary"].tap()
        XCTAssertTrue(app.staticTexts["Resting"].waitForExistence(timeout: 5))
        XCTAssertTrue(clock.label.contains(":"))
        capture("rest")
        app.buttons["watch.primary"].tap()
        XCTAssertTrue(app.staticTexts["Lifting"].waitForExistence(timeout: 5))
        XCTAssertEqual(load.value as? String, "60.5 kg")
        XCTAssertEqual(app.buttons["watch.reps"].value as? String, "× " + reps)
        app.swipeUp()
        app.buttons["watch.finish"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
                                                      "Finish workout", "watch.finish")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture("finish")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Start a workout on iPhone."].waitForExistence(timeout: 5))
    }

    func testDecliningRecordingLeavesControlsAndSecondsAvailable() {
        continueAfterFailure = false
        app.launchEnvironment["BOFIT_WATCH_DEMO"] = "offer"
        app.launchEnvironment["BOFIT_WATCH_LANGUAGE"] = "en"
        app.launch()
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        capture("recording-choice")
        skip.tap()
        let clock = app.staticTexts["watch.clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertTrue(clock.label.contains(":"))
        app.buttons["watch.primary"].tap()
        XCTAssertTrue(app.staticTexts["Resting"].waitForExistence(timeout: 5))
        XCTAssertTrue(clock.label.hasPrefix("0:"))
        XCTAssertTrue(app.buttons["watch.health"].exists)
        capture("rest-without-recording")
    }

    func testLocalizedEditorsAndRest() {
        continueAfterFailure = false
        for (language, title) in [("zh-Hans", "开始下一组"), ("ja", "次のセットを開始"), ("ko", "다음 세트 시작")] {
            app.launchEnvironment["BOFIT_WATCH_DEMO"] = "rest"
            app.launchEnvironment["BOFIT_WATCH_LANGUAGE"] = language
            app.launch()
            let primary = app.buttons["watch.primary"]
            XCTAssertTrue(primary.waitForExistence(timeout: 10))
            XCTAssertEqual(primary.label, title)
            XCTAssertTrue(primary.isHittable)
            capture(language + "-rest")
            app.buttons["watch.weight"].tap()
            let value = app.staticTexts["watch.editor.value"]
            XCTAssertTrue(value.waitForExistence(timeout: 5))
            let initial = value.label
            XCUIDevice.shared.rotateDigitalCrown(delta: 0.25)
            XCTAssertNotEqual(initial, value.label)
            capture(language + "-weight")
            app.terminate()
        }
    }
}
