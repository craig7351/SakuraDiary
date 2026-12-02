import Photos
import UIKit
import XCTest

@MainActor
final class FoodAnalysisTests: XCTestCase {
    private let app = XCUIApplication()

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), label)
        if !button.isHittable { app.swipeUp() }
        button.tap()
    }

    private func addPizza(_ url: URL) throws {
        let permissions = expectation(description: "允許測試工具加入披薩照片")
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            XCTAssertEqual(status, .authorized)
            permissions.fulfill()
        }
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if PHPhotoLibrary.authorizationStatus(for: .addOnly) == .notDetermined,
           alert.waitForExistence(timeout: 10) {
            let allow = alert.buttons.matching(NSPredicate(format: "label IN %@",
                ["允許", "Allow", "Only Add Photos", "只加入照片", "僅加入照片"])).firstMatch
            XCTAssertTrue(allow.exists, alert.debugDescription)
            allow.tap()
        }
        wait(for: [permissions], timeout: 15)
        try PHPhotoLibrary.shared().performChangesAndWait {
            PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)?.creationDate = Date()
        }
    }

    // Match the test image's center crop before tapping any photo from a personal library.
    private func signature(_ image: UIImage) -> [UInt8] {
        let side = min(image.size.width, image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let thumb = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8), format: format).image { _ in
            let w = 8 * image.size.width / side, h = 8 * image.size.height / side
            image.draw(in: CGRect(x: (8-w)/2, y: (8-h)/2, width: w, height: h))
        }
        var bytes = [UInt8](repeating: 0, count: 8 * 8 * 4)
        let context = CGContext(data: &bytes, width: 8, height: 8, bitsPerComponent: 8,
                                bytesPerRow: 32, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(thumb.cgImage!, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        return bytes.enumerated().compactMap { $0.offset % 4 == 3 ? nil : $0.element }
    }

    func testFoodPhotoWithIntelligencePreference() throws {
        continueAfterFailure = false
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Pizza", withExtension: "jpg"))
        try addPizza(fixture)
        let reference = signature(try XCTUnwrap(UIImage(contentsOfFile: fixture.path)))
        app.launchEnvironment["SAKURA_UI_TEST_RUN"] = UUID().uuidString
        app.launch()
        let guidance = app.switches["顯示每日熱量估算"]
        XCTAssertTrue(guidance.waitForExistence(timeout: 10))
        guidance.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        tap("先記第一餐")
        tap("關閉")

        let preference = app.switches["優先使用 Apple Intelligence"]
        func change(_ oldValue: String, to newValue: String) {
            XCTAssertEqual(preference.value as? String, oldValue)
            preference.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            XCTAssertEqual(preference.value as? String, newValue)
            app.navigationBars.buttons["儲存"].tap()
            app.terminate()
            app.launch()
            tap("編輯個人設定")
            XCTAssertEqual(preference.value as? String, newValue)
        }
        tap("編輯個人設定")
        let status = app.staticTexts["foodAnalysisStatus"]
        XCTAssertTrue(status.exists)
        XCTAssertFalse(status.label.isEmpty)
        print("FOOD_STATUS", status.label)
        let cancel = app.navigationBars.buttons["取消"]
        XCTAssertLessThan(cancel.frame.midX, app.navigationBars.buttons["儲存"].frame.midX)
        preference.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(preference.value as? String, "0")
        cancel.tap()
        tap("編輯個人設定")
        change("1", to: "0")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '食物照片使用原有'")).firstMatch.exists)
        change("0", to: "1")
        let available = status.label == "此裝置支援 Apple Intelligence 食物照片分析。"
        tap("取消")
        tap("拍照或新增餐點")
        tap("從相簿選照片")
        let photos = app.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 15))
        let candidates = photos.allElementsBoundByIndex.prefix(3).filter(\.isHittable)
        let match = candidates.map { photo in
            let sample = signature(photo.screenshot().image)
            let total = zip(reference, sample).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
            return (photo, Double(total) / Double(reference.count))
        }.min { $0.1 < $1.1 }
        let pizza = try XCTUnwrap(match)
        XCTAssertLessThan(pizza.1, 25, "找不到測試披薩")
        pizza.0.tap()

        let name = app.textFields["名稱"]
        XCTAssertTrue(name.waitForExistence(timeout: 150))
        let meal = try XCTUnwrap(name.value as? String)
        let calories = try XCTUnwrap(app.textFields["熱量"].value as? String)
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Apple Intelligence 估算' OR label CONTAINS '離線食物辨識'")).firstMatch
        XCTAssertTrue(note.exists)
        print("FOOD_RESULT", meal, calories, note.label)
        XCTAssertTrue(["披薩", "比薩", "pizza"].contains { meal.lowercased().contains($0) }, meal)
        XCTAssertGreaterThan(try XCTUnwrap(Double(calories)), 0)
        if !available { XCTAssertTrue(note.label.contains("離線食物辨識")) }
        tap("取消")
    }
}
