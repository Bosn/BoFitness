import XCTest

enum UITestTab {
    case train, insights, history, settings

    private var selectors: (identifier: String, labels: [String], index: Int) {
        switch self {
        case .train: return ("tab.train", ["Train", "训练", "トレーニング", "훈련"], 0)
        case .insights: return ("tab.dashboard", ["Insights", "分析", "분석"], 1)
        case .history: return ("tab.history", ["History", "历史", "履歴", "기록"], 2)
        case .settings: return ("tab.settings", ["Settings", "设置", "設定", "설정"], 3)
        }
    }

    func control(in app: XCUIApplication) -> XCUIElement {
        let target = selectors
        // Duo's vertical system bar exposes buttons outside the standard tab-bar hierarchy.
        let match = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@",
                                                       target.identifier, target.labels)).firstMatch
        if match.waitForExistence(timeout: 3) { return match }
        return app.tabBars.firstMatch.buttons.element(boundBy: target.index)
    }
}
