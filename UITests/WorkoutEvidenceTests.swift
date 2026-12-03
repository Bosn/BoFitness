import XCTest

final class WorkoutEvidenceTests: XCTestCase {
    func testFeelingSelectionAndPreviousBenchSetTimestamp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = [
            "-BoFitUITesting", "-BoFitReset", "-BoFitDemo", "-interfaceLanguage", "en",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }

        func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
            let button = app.buttons.matching(identifier: id).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 8), id, file: file, line: line)
            let scroll = app.scrollViews.firstMatch
            let bottom = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.72))
            let top = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.28))
            for _ in 0..<6 {
                if button.isHittable { break }
                bottom.press(forDuration: 0.06, thenDragTo: top)
            }
            for _ in 0..<6 {
                if button.isHittable { break }
                top.press(forDuration: 0.06, thenDragTo: bottom)
            }
            XCTAssertTrue(button.isHittable, id, file: file, line: line)
            button.tap()
        }

        tap("training.preset.chest-triceps")
        tap("training.pre.great")
        XCTAssertTrue(app.buttons["training.pre.great"].isSelected)
        XCTAssertTrue(app.buttons["training.start"].exists)
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")

        // In the demo's last bench workout, two sets tie at 55 kg × 8. The later
        // set finished at 18:36, four calendar days before the tour began.
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -4, to: calendar.startOfDay(for: .now))!
        let finish = calendar.date(byAdding: .minute, value: 18 * 60 + 36, to: day)!
        let stamp = finish.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened)
            .locale(Locale(identifier: "en")))
        let sameSet = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "55 kg × 8", stamp
        )).firstMatch
        XCTAssertTrue(sameSet.waitForExistence(timeout: 8),
                      "The previous performance must show the real set and its full completion time together.")
    }
}
