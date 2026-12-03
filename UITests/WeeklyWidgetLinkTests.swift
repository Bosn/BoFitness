import XCTest

final class WeeklyWidgetLinkTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.terminate()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset", "-BoFitDemo",
                               "-interfaceLanguage", "en", "-AppleLanguages", "(en)"]
        app.launch()
        // XCTest can relaunch the app to deliver a URL. Reuse the running workout's library.
        app.launchArguments.removeAll { $0 == "-BoFitReset" || $0 == "-BoFitDemo" }
    }

    override func tearDownWithError() throws { app.terminate() }


    func testWidgetWeekListsTheExerciseAndItsActualWeightImprovement() throws {
        app.buttons["training.preset.chest-triceps"].tap()
        app.buttons["training.start"].tap()
        app.buttons["training.addExercise"].tap()
        app.buttons["catalog.exercise.barbell-bench-press"].tap()
        app.buttons["training.startSet"].tap()
        app.buttons["training.weight"].tap()
        app.buttons["training.weight.step.plus5"].tap()
        app.buttons["training.entry.done"].tap()
        // Editing the weight keeps the set lifting; completing it records the result.
        app.buttons["training.completeSet"].tap()
        XCTAssertTrue(app.buttons["training.startNextSet"].waitForExistence(timeout: 8))
        app.buttons["training.finish"].tap()
        app.buttons["training.done"].tap()

        app.open(try XCTUnwrap(URL(string: "bofit://insights/week")))
        let record = app.descendants(matching: .any).matching(identifier: "dashboard.week.record.barbell-bench-press").firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 8))
        XCTAssertTrue(record.label.contains("55 to 60 kilograms"), record.label)
    }

    func testWidgetLinkSelectsCalendarWeekWithoutInterruptingTraining() throws {
        UITestTab.insights.control(in: app).tap()
        let month = app.buttons["dashboard.range.30"]
        XCTAssertTrue(month.waitForExistence(timeout: 8))
        XCTAssertTrue(month.isSelected)

        UITestTab.train.control(in: app).tap()
        app.buttons["training.start"].tap()
        XCTAssertTrue(app.buttons["training.finish"].waitForExistence(timeout: 8))

        let url = try XCTUnwrap(URL(string: "bofit://insights/week"))
        app.open(url)
        let week = app.buttons["dashboard.range.week"]
        XCTAssertTrue(week.waitForExistence(timeout: 8))
        XCTAssertTrue(week.isSelected)
        let seven = app.buttons["dashboard.range.7"]
        seven.tap()
        XCTAssertTrue(seven.isSelected)
        app.open(url)
        XCTAssertTrue(week.isSelected)

        UITestTab.train.control(in: app).tap()
        XCTAssertTrue(app.buttons["training.finish"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["training.addExercise"].exists)
    }
}
