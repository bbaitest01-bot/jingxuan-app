// Vercel 建置時執行：用環境變數產生 config.js（金鑰不進 repo）
// 需要的環境變數：SUPABASE_URL、SUPABASE_ANON_KEY（anon key 本來就是公開用的，靠 RLS 保護資料）
const fs = require('fs');
const url = process.env.SUPABASE_URL, key = process.env.SUPABASE_ANON_KEY;
if (!url || !key) { console.error('缺少 SUPABASE_URL 或 SUPABASE_ANON_KEY'); process.exit(1); }
fs.writeFileSync(__dirname + '/config.js', 'window.TB_CONFIG=' + JSON.stringify({ url, key }) + ';\n');
console.log('config.js 已產生');
