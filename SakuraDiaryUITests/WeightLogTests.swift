import XCTest

@MainActor
final class WeightLogTests: XCTestCase {
    func testDailyWeightLifecycle() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["SAKURA_UI_TEST_RUN"] = UUID().uuidString
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 8), label)
            if !button.isHittable { app.swipeUp() }
            button.tap()
        }
        let field = app.textFields["weightInput"]
        func enter(_ kg: String, replacing old: String? = nil) {
            tap("weightEntry")
            field.tap()
            if let old { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            field.typeText(kg)
            tap("儲存")
        }
        let guidance = app.switches["顯示每日熱量估算"]
        XCTAssertTrue(guidance.waitForExistence(timeout: 8))
        guidance.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        tap("先記第一餐")
        tap("關閉")
        enter("58.2")
        XCTAssertTrue(app.buttons["weightEntry"].label.contains("58.2"))
        tap("日曆")
        let cal = Calendar(identifier: .gregorian)
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: Date()))
        if cal.component(.day, from: Date()) == 1 { tap("上個月") }
        let parts = cal.dateComponents([.month, .day], from: yesterday)
        tap("\(parts.month!)月\(parts.day!)日")
        enter("58.7")
        enter("58.6", replacing: "58.7")
        tap("日記")
        tap("查看趨勢")
        XCTAssertTrue(app.staticTexts["比 1 天前少 0.4 kg"].waitForExistence(timeout: 5))
        let chart = app.descendants(matching: .any)["weightChart"].firstMatch
        XCTAssertTrue(chart.exists)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.45)).tap()
        XCTAssertTrue(app.staticTexts["selectedWeight"].label.contains("58.6"))
        for interval in ["7 天", "90 天", "30 天"] { tap(interval) }
        XCTAssertTrue(app.staticTexts["58.6 kg"].exists)
        tap("關閉")
        tap("日曆")
        tap("weightEntry")
        tap("刪除這筆體重")
        tap("確認刪除")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["weightEntry"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["weightEntry"].label.contains("58.2"))
        tap("查看趨勢")
        XCTAssertFalse(app.staticTexts["58.6 kg"].exists)
        XCTAssertTrue(app.staticTexts["58.2 kg"].exists)
    }
}
