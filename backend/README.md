# TrashNow 零月費資料後端（六都 Open Data + Cloudflare Worker）

本後端設計目標是 **$0/月 維運成本**，分為兩層：

1. **靜態資料層（GitHub Actions + GitHub Pages）**
   - 每週自動執行 `backend/etl/build_packs.py`（純 Python 3 標準函式庫，不需安裝任何套件）。
   - 將六都官方清運點、國定假日（`ruyut/TaiwanCalendar`）、臺北市資源回收分類字典（`dataset/15923`）清洗為統一精簡 Schema 並壓縮成 `.json.gz`。
   - 部署至免費 GitHub Pages 作為 CDN，iOS App 只下載使用者所在的單一縣市壓縮檔（約 200～600 KB）。

2. **即時代理層（Cloudflare Workers Free Tier，每日 100,000 次免費請求）**
   - `GET /live/:city`：代理新北市等官方即時 GPS，Edge Cache 30 秒，避免直連政府伺服器逾時或被限流。
   - `GET /alerts`：代理 NCDR 民生示警公開資料（天然災害停班停課）並合併靜態連假公告，Edge Cache 10 分鐘。

## 快速上線步驟（約 5 分鐘）

### 1. 啟用免費靜態 CDN（GitHub Pages）
1. 將本專案 Push 到您的 GitHub 倉庫。
2. 到倉庫 `Settings → Pages`，將 Source 設為 **GitHub Actions**。
3. 到 `Actions → Sync Taiwan Six-City Garbage Open Data`，點選 **Run workflow** 立即產生六都資料包。
4. 取得您的 Pages 網址，例如 `https://<user>.github.io/<repo>`。

### 2. 部署免費即時代理（Cloudflare Workers）
```bash
cd backend/worker
npm install
# 修改 wrangler.toml 中的 STATIC_BASE_URL 為您的 GitHub Pages 網址
npx wrangler login
npx wrangler deploy
```

### 3. 設定 iOS App 連線網址
將 `ios/Shared/Config/AppEndpoints.swift` 中的 `staticBaseURL` 與 `workerBaseURL` 填入以上兩個網址即可（未填寫時，App 會自動使用內建的六都示範種子資料離線運作）。
