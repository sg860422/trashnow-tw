# 倒垃圾 TrashNow — 台灣六都純原生 SwiftUI 垃圾車 App

一款專為台灣六都（台北、新北、桃園、台中、台南、高雄）設計的**超輕量、極致省電、零月費後端**純原生 iOS App。

## 專案特色
- **100% 純原生 SwiftUI（iOS 17+）**：零第三方肥大套件，使用原生 MapKit 與 SF Symbols，App 體積輕巧、啟動迅速。
- **3 秒極簡資訊架構**：全螢幕地圖＋三段式 Bottom Sheet，開啟即看下一班車倒數、建議出門時間與**今日資源回收細分類**。
- **六都當日回收分類引擎＋離線速查**：
  - 臺北市：週一／五「平面類」、週二／四／六「立體類」＋其他類、週三／日停收。
  - 臺中市：行政區分日回收（中／東／南／西／北屯／南屯 vs 北區／西屯區 vs 週六全收）。
  - 新北／桃園／台南／高雄：依路線 `recycleDays` 顯示當日是否有回收車。
  - 過時或停收日自動預告「下次收運分類」，並內建離線「這個可以丟嗎？」物品分類字典。
- **第一版即支援完整 iOS 生態**：主畫面 Small／Medium Widget、鎖定畫面小工具、**動態島（Dynamic Island／Live Activity）**即時倒數、100% 本機週期到站提醒（內含當日回收分類）。
- **特殊節假日與颱風停班課提醒**：整合台灣國定假日（春節除夕～初四）與 NCDR 天然災害停班停課示警，異動前自動浮現橫幅提醒。
- **極致省電**：絕不背景持續開 GPS（僅單次定位）；本機排程通知斷網仍準時；即時 GPS 僅於前台清運時段內每 30 秒按需輪詢。
- **零月費後端**：GitHub Actions + GitHub Pages（免費靜態 CDN）＋ Cloudflare Workers（免費額度即時 GPS 與停班課代理）。

## 快速啟動 iOS 專案

```bash
# 1. 若尚未安裝 XcodeGen（一鍵產生完整 .xcodeproj，含主 App + Widget Extension + 單元測試）
brew install xcodegen

# 2. 產生 Xcode 專案並開啟
cd ios
xcodegen generate
open TrashNow.xcodeproj
```

或在 Xcode 選單選擇 **File → Open** 開啟 `ios/Package.swift` 直接執行核心引擎單元測試（`⌘U`）。

## 零月費後端部署
請參考 [`backend/README.md`](backend/README.md)，約 5 分鐘即可啟用 GitHub Pages 每週自動同步六都 Open Data 與 Cloudflare Workers 即時 GPS 代理。
