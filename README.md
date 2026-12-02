# 櫻日食記 SakuraDiary

繁體中文的 iPhone 飲食日記。用相機或系統相簿選取食物照片，確認名稱、份量和估算熱量，再儲存到日曆。營養標示使用 Vision OCR，食物分析能使用裝置端 Apple Intelligence，無法使用時會切回離線分類。

## 功能

- 依餐別記錄或補記餐點，查看每日攝取量與近七日趨勢。
- 保存 WebP 照片，從每日相簿與總相簿回顧餐點。
- 記錄每日體重，查看 7、30 或 90 天趨勢。
- 日記及照片保存於裝置。詳見[隱私權說明](隱私權說明.md)。

![櫻日食記介面](預覽/櫻花小貓介面.png)

## 建置

使用 Xcode 27.2 開啟 SakuraDiary.xcodeproj，選取 SakuraDiary scheme 和 iPhone 模擬器後執行。App 最低支援 iOS 17，Apple Intelligence 食物照片分析需要 iOS 27 與支援影像輸入的裝置端模型。安裝到自己的 iPhone 時，在 Signing & Capabilities 選擇自己的開發團隊與唯一的 Bundle Identifier，並同步調整 UI 測試 target 的簽署設定。

## 測試

在 Xcode 選 Product → Test。UI 測試使用獨立日記，涵蓋照片辨識偏好、相簿選圖與體重紀錄。選圖測試會將一張披薩範例照片加入測試裝置的系統相簿。

## 第三方元件

WebP 編碼程式庫使用隨附的 [libwebp 授權](Vendor/libwebp-COPYING)及[專利授權](Vendor/libwebp-PATENTS)。MobileNetV2Int8LUT 取自 [Apple Core ML 模型庫](https://developer.apple.com/machine-learning/models/)，模型中列有原作者與上游來源，另附 [TensorFlow Models 授權](Vendor/tensorflow-models-LICENSE)。

## 專案授權

原創程式碼採用 [MIT License](LICENSE)。第三方元件依各自授權散布。
