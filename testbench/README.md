# 經選測試台（4-S）

組員驗收 App 用的網頁，原本是 Claude 成品，2026-12-05 搬進專題，**不編進 Flutter App**。

- 網頁：`index.html`（單一檔案）
- 資料：Supabase `testbench_docs`，成員名單 `testbench_members`（見 `supabase/migrations/20261205_testbench.sql`）
- 登入：經選助手帳號；只有成員名單上的帳號看得到、寫得進資料。加成員只能在 Supabase 後台做
- 上線：獨立的 Vercel 專案，Root Directory 設 `testbench/`，環境變數 `SUPABASE_URL`、`SUPABASE_ANON_KEY`；建置時 `build-config.js` 產生 `config.js`
- 本機看：複製 `config.example.js` 成 `config.js` 填入，再用任一靜態伺服器開這個資料夾
