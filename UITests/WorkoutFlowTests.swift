import XCTest

final class WorkoutFlowTests: XCTestCase {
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
        XCUIDevice.shared.orientation = .portrait
    }

    func testWeightEditKeepsLiftingThenNextSetCarriesTheResultAcrossRotations() {
        tap("training.preset.chest-triceps")
        tap("training.pre.great")
        capture("Training setup")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")
        tap("training.startSet")

        // Editing the lifting set never starts rest. Keep editing through rotation.
        tap("training.weight")
        let weight = element("training.weight.input")
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        let previousWeight = weight.value as? String ?? ""
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previousWeight.count))
        weight.typeText("12.")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(weight.value as? String, "12.")
        weight.typeText("5")
        XCTAssertEqual(weight.value as? String, "12.5")
        tap("training.entry.done")
        XCTAssertTrue(element("training.completeSet").waitForExistence(timeout: 5))
        XCTAssertFalse(element("training.startNextSet").exists)
        XCTAssertEqual(element("training.weight").value as? String, "12.5 kg")
        // A partly occluded control can report hittable behind the translucent navigation bar.
        let reps = element("training.reps")
        let scroll = app.scrollViews.firstMatch
        let center = scroll.frame.midY
        let dragStart = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.5))
        for _ in 0..<6 where abs(reps.frame.midY - center) > 48 {
            let distance = min(66, max(-66, center - reps.frame.midY))
            let dragEnd = dragStart.withOffset(CGVector(dx: 0, dy: distance))
            dragStart.press(forDuration: 0.06, thenDragTo: dragEnd, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertLessThanOrEqual(abs(reps.frame.midY - center), 48)
        reps.tap()
        tap("training.reps.14")
        XCTAssertTrue(element("training.completeSet").waitForExistence(timeout: 5))
        XCTAssertEqual(element("training.reps").value as? String, "14")
        capture("Training lifting after edits in landscape")

        tap("training.completeSet")
        XCTAssertTrue(element("training.startNextSet").waitForExistence(timeout: 5))
        capture("Training rest in landscape")
        XCUIDevice.shared.orientation = .landscapeRight
        tap("training.startNextSet")
        // The next set starts from the previous result.
        XCTAssertTrue(element("training.completeSet").waitForExistence(timeout: 5))
        XCTAssertEqual(element("training.weight").value as? String, "12.5 kg")
        XCTAssertEqual(element("training.reps").value as? String, "14")
        tap("training.finish")
        tap("training.post.feltStrong")
        tap("training.post.recovery")
        tap("training.done")

        XCUIDevice.shared.orientation = .portrait
        let dashboard = element("tab.dashboard")
        if dashboard.exists { dashboard.tap() } else { app.buttons["Insights"].firstMatch.tap() }
        tap("dashboard.range.90")
        XCTAssertTrue(element("dashboard.range.90").isSelected)
        XCUIDevice.shared.orientation = .landscapeRight
        XCTAssertTrue(element("dashboard.range.90").isSelected)
        XCTAssertTrue(app.staticTexts["Exercise trend"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Personal reflections"].exists)
        capture("Dashboard in landscape")
    }

    func testProgressTurnsGreenDuringRestAndCelebratesOnlyTheCompletedWorkingRecord() {
        app.launchArguments += ["-BoFitDemo", "-appearance", "light"]
        app.launch()
        tap("training.preset.chest-triceps")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")

        let progress = element("training.setProgress")
        XCTAssertEqual(progress.value as? String, "Completed 0 of 4")
        XCTAssertEqual(element("training.weight").value as? String, "55 kg")
        XCTAssertEqual(element("training.reps").value as? String, "8")
        XCTAssertTrue(element("training.previousPerformance").exists)
        XCTAssertTrue(element("training.allTimePerformance").exists)
        tap("training.warmup")
        tap("training.difficulty.veryEasy")
        XCTAssertTrue(element("training.difficulty.veryEasy").isSelected)
        XCTAssertTrue(element("training.difficulty.hard").exists)
        capture("exercise-reference-and-warmup")
        app.scrollViews.firstMatch.swipeDown()
        tap("training.startSet")
        XCTAssertEqual(progress.value as? String, "Completed 0 of 4. Set 1 in progress")
        capture("set-1-lifting")
        tap("training.weight")
        tap("training.weight.step.plus5")
        tap("training.entry.done")
        tap("training.completeSet")
        XCTAssertFalse(element("training.weightRecord").exists)
        XCTAssertEqual(progress.value as? String, "Completed 1 of 4")

        tap("training.startNextSet")
        XCTAssertEqual(progress.value as? String, "Completed 1 of 4. Set 2 in progress")
        XCTAssertFalse(element("training.weightRecord").exists)
        app.scrollViews.firstMatch.swipeDown()
        tap("training.completeSet")
        XCTAssertTrue(element("training.weightRecord").exists)
        capture("set-2-completed-record")
        XCTAssertEqual(progress.value as? String, "Completed 2 of 4")
        XCTAssertTrue(element("training.startNextSet").exists)
        capture("set-2-completed-during-rest")

        tap("training.startNextSet")
        XCTAssertEqual(progress.value as? String, "Completed 2 of 4. Set 3 in progress")
        XCTAssertFalse(element("training.warmup").exists)
        capture("set-3-lifting")
        tap("training.weight")
        tap("training.weight.step.plus5")
        tap("training.entry.done")
        tap("training.completeSet")
        let record = element("training.weightRecord")
        XCTAssertTrue(record.waitForExistence(timeout: 2))
        XCTAssertTrue(record.label.contains("65 kg"), record.label)
        capture("set-3-consecutive-record")
        tap("training.startNextSet")
        tap("training.completeSet")
        XCTAssertFalse(record.exists)
        tap("training.weight")
        tap("training.weight.step.plus5")
        tap("training.entry.done")
        XCTAssertTrue(record.waitForExistence(timeout: 2))
        XCTAssertTrue(record.label.contains("70 kg"), record.label)
        capture("rest-correction-record")
    }

    func testPoundEntrySurvivesUnitChangesAndRelaunch() throws {
        tap("training.preset.chest-triceps")
        tap("training.start")
        tap("training.addExercise")
        tap("catalog.exercise.barbell-bench-press")
        tap("training.startSet")
        tap("training.weight")
        tap("training.unit.lb")
        let input = app.textFields["training.weight.input"]
        let previous = try XCTUnwrap(input.value as? String)
        input.tap()
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        input.typeText("100")
        tap("training.entry.done")
        XCTAssertEqual(element("training.weight").value as? String, "100 lb")
        relaunchKeepingRecords()
        XCTAssertEqual(element("training.weight").value as? String, "100 lb")
        tap("training.weight")
        tap("training.unit.kg")
        XCTAssertEqual(input.value as? String, "45.36")
        tap("training.entry.done")
        XCTAssertEqual(element("training.weight").value as? String, "45.36 kg")
        tap("training.weight")
        tap("training.unit.lb")
        XCTAssertEqual(input.value as? String, "100")
        tap("training.weight.step.plus2_5")
        XCTAssertEqual(input.value as? String, "102.5")
        capture("pounds-editor")
        tap("training.entry.done")
        tap("training.completeSet")
        tap("training.startNextSet")
        XCTAssertEqual(element("training.weight").value as? String, "102.5 lb")
    }

    func testDevelopmentSigningReminderAppearsOnEachOpeningWithin48Hours() {
        app.launchArguments += ["-BoFitProvisioningHours", "47"]
        app.launch()
        let reminder = app.alerts["Development signing expires soon"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        capture("development-signing-reminder")
        reminder.buttons["OK"].tap()
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 3))
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 3) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        reminder.buttons["OK"].tap()
        app.terminate()
        app.launchArguments.removeLast()
        app.launchArguments.append("49")
        app.launch()
        XCTAssertTrue(element("training.start").waitForExistence(timeout: 5))
        XCTAssertFalse(reminder.exists)
    }

    func testOptionalReflectionDraftsSurviveRelaunch() {
        tap("training.preset.chest-triceps")
        let pre = app.textViews["training.pre.note"]
        reveal(pre)
        pre.tap()
        let firstLine = "Test vault"
        let secondLine = "Fictional training log"
        let preDraft = firstLine + "\n" + secondLine
        pre.typeText(firstLine)
        assertDraft(firstLine, in: pre, stage: "after typing the first line")
        pre.typeText(XCUIKeyboardKey.return.rawValue)
        assertDraft(firstLine + "\n", in: pre, stage: "after inserting the newline")
        pre.typeText(secondLine)
        assertDraft(preDraft, in: pre, stage: "before relaunch")
        relaunchKeepingRecords()
        assertDraft(preDraft, in: pre, stage: "after relaunch")
        tap("training.start")
        tap("training.finish")
        let post = app.textViews["training.post.note"]
        reveal(post)
        post.tap()
        let postDraft = "Test reflection"
        post.typeText(postDraft)
        assertDraft(postDraft, in: post, stage: "before relaunch")
        relaunchKeepingRecords()
        assertDraft(postDraft, in: post, stage: "after relaunch")
        tap("training.done")
        let session = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        session.tap()
        XCTAssertTrue(app.staticTexts[postDraft].waitForExistence(timeout: 5))
    }

    private func assertDraft(_ text: String, in field: XCUIElement, stage: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        let result = XCTWaiter.wait(for: [expected], timeout: 10)
        let actual = field.value as? String
        XCTAssertEqual(result, .completed, "Expected the complete draft \(stage). Found: \(String(reflecting: actual))",
                       file: file, line: line)
    }

    func testTrainingDockStaysTappableWhileScrollingInEveryOrientation() {
        app.launchArguments += ["-BoFitDemo"]
        app.launch()
        tap("training.preset.chest-triceps")

        let orientations: [(UIDeviceOrientation, String)] = [
            (.portrait, "portrait"), (.landscapeLeft, "landscape-left"), (.landscapeRight, "landscape-right")
        ]
        for (orientation, name) in orientations {
            XCUIDevice.shared.orientation = orientation
            assertPinned("training.start")
            capture("dock-\(name)-ready")
        }
        app.buttons["training.start"].tap()
        assertPinned("training.addExercise", also: "training.finish")
        app.buttons["training.addExercise"].tap()
        tap("catalog.exercise.barbell-bench-press")
        assertPinned("training.startSet", also: "training.finish")
        app.buttons["training.startSet"].tap()
        for (orientation, name) in orientations {
            XCUIDevice.shared.orientation = orientation
            assertPinned("training.completeSet", also: "training.finish")
            capture("dock-\(name)-lifting")
        }
        app.buttons["training.completeSet"].tap()
        assertPinned("training.startNextSet", also: "training.finish")
        app.buttons["training.finish"].tap()
        for (orientation, name) in orientations {
            XCUIDevice.shared.orientation = orientation
            assertPinned("training.done")
            capture("dock-\(name)-summary")
        }
        app.buttons["training.done"].tap()
        let session = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 5))
    }

    func testStartWorkoutStaysReachableWithTheNoteKeyboardOpen() {
        tap("training.preset.chest-triceps")
        let note = element("training.pre.note")
        reveal(note)
        note.tap()
        note.typeText("Fictional setup note")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["training.start"].isHittable)

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["training.start"].isHittable)
        capture("dock-landscape-note-keyboard")
        app.buttons["training.start"].tap()
        XCTAssertTrue(app.buttons["training.addExercise"].waitForExistence(timeout: 5))
    }

    private func assertPinned(_ id: String, also secondaryID: String? = nil,
                              file: StaticString = #filePath, line: UInt = #line) {
        let action = app.buttons[id]
        let scroll = app.scrollViews.firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 6), id, file: file, line: line)
        XCTAssertTrue(action.isHittable, id, file: file, line: line)
        XCTAssertGreaterThanOrEqual(action.frame.minY + 1, scroll.frame.maxY, id, file: file, line: line)
        let top = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.25))
        let bottom = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.75))
        for _ in 0..<3 { bottom.press(forDuration: 0.05, thenDragTo: top) }
        XCTAssertTrue(action.isHittable, id, file: file, line: line)
        XCTAssertGreaterThanOrEqual(action.frame.minY + 1, scroll.frame.maxY, id, file: file, line: line)
        if let secondaryID {
            XCTAssertTrue(app.buttons[secondaryID].isHittable, secondaryID, file: file, line: line)
        }
        top.press(forDuration: 0.05, thenDragTo: bottom)
        XCTAssertTrue(action.isHittable, id, file: file, line: line)
    }

    private func relaunchKeepingRecords() {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-BoFitReset" }
        app.launch()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let control = element(identifier)
        reveal(control, file: file, line: line)
        control.tap()
    }

    private func reveal(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.waitForExistence(timeout: 5), "Missing \(control)", file: file, line: line)
        // Swipe inside the content, away from the system tab bar and home indicator.
        // Drags from a window edge in short landscape layouts control the device.
        let scroll = app.scrollViews.firstMatch
        let surface = scroll.exists ? scroll : app!
        let top = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.28))
        let bottom = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.72))
        for _ in 0..<5 where !control.isHittable { bottom.press(forDuration: 0.06, thenDragTo: top) }
        for _ in 0..<5 where !control.isHittable { top.press(forDuration: 0.06, thenDragTo: bottom) }
        XCTAssertTrue(control.isHittable, "Unreachable \(control)", file: file, line: line)
    }
}
