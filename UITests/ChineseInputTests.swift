import UIKit
import XCTest

final class ChineseInputTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-BoFitUITesting", "-BoFitReset", "-interfaceLanguage", "zh-Hans"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    func testPastedChineseSearchAndMultilineNoteSurviveRelaunch() {
        tap("training.preset.chest-triceps")
        let note = field("training.pre.note")
        note.tap()
        let text = "上肢训练 RPE 7\n第二组 12 kg"
        paste(text, into: note)
        assertText(text, in: note)
        finishAndVerify(note: text, usingPinyin: false)
    }

    func testComposedPinyinSearchAndMultilineNoteSurviveRelaunch() throws {
        tap("training.preset.chest-triceps")
        let setup = XCTAttachment(screenshot: app.screenshot())
        setup.name = "Simplified Chinese workout setup"
        setup.lifetime = .keepAlways
        add(setup)
        let note = field("training.pre.note")
        note.tap()
        try selectPinyinKeyboard()
        compose("jintian", candidate: "今天", into: note)
        let suffix = " RPE 7\n12 kg"
        note.typeText(suffix)
        let text = "今天" + suffix
        assertText(text, in: note)
        finishAndVerify(note: text, usingPinyin: true)
    }

    private func finishAndVerify(note: String, usingPinyin: Bool) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-BoFitReset" }
        app.launch()
        assertText(note, in: field("training.pre.note"))
        tap("training.start")
        tap("training.addExercise")
        let search = field("catalog.search")
        search.tap()
        if usingPinyin {
            // Keyboard modes can be remembered separately for different input traits.
            do { try selectPinyinKeyboard() } catch {
                XCTFail("Could not reselect the Pinyin keyboard for search: \(error)")
                return
            }
            compose("yaling", candidate: "哑铃", into: search)
        } else {
            paste("哑铃", into: search)
            assertText("哑铃", in: search)
        }
        XCTAssertTrue(element("catalog.exercise.dumbbell-bench-press").waitForExistence(timeout: 5))
        XCTAssertFalse(element("catalog.exercise.barbell-bench-press").exists)
        tap("catalog.exercise.dumbbell-bench-press")
        tap("training.finish")
        tap("training.done")
        let recorded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.session.'")).firstMatch
        XCTAssertTrue(recorded.waitForExistence(timeout: 5))
        recorded.tap()
        XCTAssertTrue(app.staticTexts[note].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["哑铃卧推"].exists)
    }

    private func selectPinyinKeyboard() throws {
        let globe = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@ OR label IN %@",
            ["Next keyboard", "nextKeyboard", "NextKeyboard"],
            ["Next keyboard", "Switch Keyboard", "下一个键盘", "下一键盘", "切换键盘", "次のキーボード"]
        )).firstMatch
        guard globe.waitForExistence(timeout: 4) else {
            captureKeyboardState("Missing keyboard switcher")
            throw XCTSkip("Enable Simplified Chinese Pinyin and show the software keyboard to run the composition scenario.")
        }
        globe.press(forDuration: 0.8)
        let pinyin = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] 'Pinyin' OR label CONTAINS '拼音' OR label CONTAINS 'ピンイン'"
        )).firstMatch
        guard pinyin.waitForExistence(timeout: 3) else {
            captureKeyboardState("Installed keyboard selector")
            throw XCTSkip("The simulator has no Simplified Chinese Pinyin keyboard in its keyboard selector.")
        }
        pinyin.tap()
    }

    private func captureKeyboardState(_ name: String) {
        let snapshot = XCTAttachment(string: app.debugDescription)
        snapshot.name = name
        snapshot.lifetime = .keepAlways
        add(snapshot)
    }

    private func compose(_ spelling: String, candidate word: String, into target: XCUIElement) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The software keyboard must be visible.")
        for letter in spelling {
            let key = keyboard.keys.matching(NSPredicate(format: "label ==[c] %@", String(letter))).firstMatch
            XCTAssertTrue(key.exists, "Missing Pinyin letter key \(letter)")
            key.tap()
        }
        // UIKit exposes its candidate strip separately from the keyboard keyplane.
        let candidate = app.cells.matching(identifier: word).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 5), "Missing Pinyin candidate \(word)")
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = "Pinyin candidate \(spelling) — \(word)"
        evidence.lifetime = .keepAlways
        add(evidence)
        candidate.tap()
        assertText(word, in: target)
    }

    private func paste(_ text: String, into target: XCUIElement) {
        UIPasteboard.general.string = text
        target.press(forDuration: 0.8)
        let control = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@", ["Paste", "粘贴", "贴上", "ペースト", "붙여넣기"]
        )).firstMatch
        if !control.waitForExistence(timeout: 3) { captureKeyboardState("Native paste menu") }
        XCTAssertTrue(control.exists, "The native editing menu must contain Paste.")
        control.tap()
    }

    private func assertText(_ text: String, in target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(target.waitForExistence(timeout: 5), file: file, line: line)
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: target)
        let result = XCTWaiter.wait(for: [matches], timeout: 5)
        if result != .completed { captureKeyboardState("Field after text input") }
        XCTAssertEqual(target.value as? String, text, file: file, line: line)
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func field(_ id: String) -> XCUIElement {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        for _ in 0..<4 where !target.isHittable { app.swipeUp() }
        return target
    }

    private func tap(_ id: String) { field(id).tap() }
}
