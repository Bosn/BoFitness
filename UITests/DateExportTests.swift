import XCTest

final class DateExportTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    func testDateRangeCountsFinishedWorkoutAndCancellationPreservesEligibility() {
        app.launchArguments += ["-interfaceLanguage", "en"]
        app.launch()

        tap(id: "training.preset.chest-triceps")
        tap(id: "training.start")
        tap(id: "training.finish")
        tap(id: "training.done")
        openSettings()

        let eligibility = app.staticTexts["Workouts ready for incremental export: 1"]
        XCTAssertTrue(eligibility.waitForExistence(timeout: 6))
        tap(id: "settings.dateRange")

        XCTAssertTrue(element("export.startDate").waitForExistence(timeout: 6))
        XCTAssertTrue(element("export.endDate").exists)
        let countRow = app.descendants(matching: .any).matching(NSPredicate(
            format: "(label == %@ AND value == %@) OR (label CONTAINS %@ AND label CONTAINS %@)",
            "Matching workouts", "1", "Matching workouts", "1"
        )).firstMatch
        let separateCount = app.cells.containing(.staticText, identifier: "Matching workouts")
            .containing(.staticText, identifier: "1").firstMatch
        XCTAssertTrue(countRow.exists || separateCount.exists, "The date range must match today's finished workout.")
        XCTAssertTrue(element("export.saveRange").isEnabled)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(eligibility.waitForExistence(timeout: 6))

        tap(id: "settings.dateRange")
        tap(id: "export.saveRange")
        let sheetClosed = NSPredicate(format: "exists == false")
        expectation(for: sheetClosed, evaluatedWith: element("export.saveRange"))
        waitForExpectations(timeout: 8)
        XCTAssertTrue(dismissSaveSheet(), "The Files save dialog should close without saving.")
        XCTAssertTrue(eligibility.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Export new workouts"].isEnabled)
        XCTAssertEqual(app.alerts.count, 0)
    }

    func testLanguageChangeUpdatesVisibleSettingsAndTrainingImmediately() {
        // A launch override for interfaceLanguage would mask the user's subsequent picker selection.
        app.launch()
        openSettings()
        chooseLanguage("English")
        expectRangeLabel("Export date range")

        chooseLanguage("简体中文")
        expectRangeLabel("按日期范围导出")
        tapTab(id: "tab.train", titles: ["训练"])
        XCTAssertTrue(app.staticTexts["今天训练前感觉怎么样？"].waitForExistence(timeout: 6))

        openSettings()
        chooseLanguage("跟随系统")
    }

    /// Leaves the Files save sheet without saving and reports whether it closed. iOS 27 offers a
    /// Cancel button; iOS 26 hides Cancel in the More menu or leaves only a downward drag.
    private func dismissSaveSheet() -> Bool {
        let cancelLabels = ["Cancel", "取消", "キャンセル", "취소"]
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Save", "存储", "保存", "저장"])).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 12), "The Files save dialog should appear.")
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", cancelLabels)).firstMatch

        if cancel.waitForExistence(timeout: 3) {
            cancel.tap()
            if waitUntilGone(save, timeout: 6) { return true }
        }

        let more = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "OverflowBarButtonItem", "More"
        )).firstMatch
        if more.exists {
            more.tap()
            if cancel.waitForExistence(timeout: 3) {
                cancel.tap()
                if waitUntilGone(save, timeout: 6) { return true }
            } else {
                // Close the menu away from its trailing anchor before dragging.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).tap()
            }
        }

        if save.exists {
            // Drag from the sheet's title bar to the bottom edge.
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.13))
            let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
            top.press(forDuration: 0.1, thenDragTo: bottom)
        }
        return waitUntilGone(save, timeout: 8)
    }

    private func waitUntilGone(_ target: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: target)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 6), "Missing \(id)", file: file, line: line)
        for _ in 0..<5 where !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable, "Unreachable \(id)", file: file, line: line)
        target.tap()
    }

    private func openSettings() {
        tapTab(id: "tab.settings", titles: ["Settings", "设置", "設定", "설정"])
    }

    private func tapTab(id: String, titles: [String]) {
        // The Duo outer display hosts its tab controls in the vertical system bar.
        let tab = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", id, titles
        )).firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 6), "Missing tab \(id)")
        tab.tap()
    }

    private func expectRangeLabel(_ label: String) {
        let matches = NSPredicate(format: "exists == true AND label == %@", label)
        expectation(for: matches, evaluatedWith: element("settings.dateRange"))
        waitForExpectations(timeout: 6)
    }

    private func chooseLanguage(_ title: String) {
        let labels = ["Interface language", "界面语言", "表示言語", "화면 언어"]
        let property = NSCompoundPredicate(orPredicateWithSubpredicates: labels.map { label in
            NSPredicate(format: "label BEGINSWITH %@", label)
        })
        // iOS 26 also exposes the picker's title as a static text inside the button; tap the button.
        let button = app.buttons.matching(property).firstMatch
        let picker = button.waitForExistence(timeout: 6) ? button : app.descendants(matching: .any).matching(property).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        picker.tap()
        let choice = app.buttons[title].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 6))
        choice.tap()
    }
}
