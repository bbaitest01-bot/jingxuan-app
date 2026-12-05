-- ============================================================================
-- 經選測試台搬進專題（全景地圖 4-S，2026-12-05 蘿蔔確認）
--
-- 測試台原本是 Claude 成品，資料存在 Claude 帳號；改存到這裡，網頁放 testbench/。
-- 這兩張表只給測試台用，App 不讀不寫，和業務資料互不影響。
--
-- testbench_docs：測試台全部資料，照原本四類分開放
--   collection：cats（題目與檢查點）／records（驗收紀錄）／versions（版本）／meta（程式版本清單）
--   doc_id：同一類裡的編號（例如 cats 的 'C'、versions 的 'v4'、meta 的 'prs'）
--   data：那一筆的內容（JSONB，欄位和原本 Claude 測試台相同）
-- testbench_members：測試台成員名單，只有名單上的帳號能讀寫 testbench_docs
--   名單只能在 Supabase 後台（service role）新增或移除，網頁上改不了
-- 權限：成員可讀、新增、修改；不開放刪除（驗收紀錄只增不改，作廢是另新增一筆 void）
-- 可重複執行
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.testbench_members (
  user_id    UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  note       TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.testbench_members IS '4-S 測試台成員名單：只有名單上的帳號能讀寫 testbench_docs；只在後台維護';
COMMENT ON COLUMN public.testbench_members.note IS '這是誰（例如組員名字），方便後台辨認';

CREATE TABLE IF NOT EXISTS public.testbench_docs (
  collection TEXT        NOT NULL,
  doc_id     TEXT        NOT NULL,
  data       JSONB       NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (collection, doc_id),
  CONSTRAINT testbench_docs_collection_check CHECK (collection IN ('cats', 'records', 'versions', 'meta')),
  CONSTRAINT testbench_docs_data_check CHECK (jsonb_typeof(data) = 'object')
);

COMMENT ON TABLE public.testbench_docs IS '4-S 經選測試台資料（原 Claude 成品資料庫搬來）';
COMMENT ON COLUMN public.testbench_docs.data IS '一筆資料的內容，欄位與原 Claude 測試台相同';

-- 判斷目前登入的人是不是測試台成員（security definer：讀名單時不受名單表本身的 RLS 限制）
CREATE OR REPLACE FUNCTION public.is_testbench_member()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.testbench_members WHERE user_id = auth.uid()
  );
$$;

REVOKE ALL ON FUNCTION public.is_testbench_member() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_testbench_member() TO authenticated;

-- 修改時自動更新 updated_at
CREATE OR REPLACE FUNCTION public.testbench_docs_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS testbench_docs_touch_updated_at ON public.testbench_docs;
CREATE TRIGGER testbench_docs_touch_updated_at
  BEFORE UPDATE ON public.testbench_docs
  FOR EACH ROW EXECUTE FUNCTION public.testbench_docs_touch_updated_at();

-- 只改一筆資料的部分欄位（例如只改某類別的 tests），在資料庫裡合併，避免兩人同時改時互相蓋掉
-- security invoker：照呼叫者的權限執行，RLS 一樣有效（非成員改不到）
CREATE OR REPLACE FUNCTION public.testbench_patch_doc(p_collection TEXT, p_doc_id TEXT, p_patch JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF jsonb_typeof(p_patch) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'patch must be a JSON object';
  END IF;
  UPDATE public.testbench_docs
     SET data = data || p_patch
   WHERE collection = p_collection AND doc_id = p_doc_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'testbench doc not found or not allowed: %/%', p_collection, p_doc_id;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.testbench_patch_doc(TEXT, TEXT, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.testbench_patch_doc(TEXT, TEXT, JSONB) TO authenticated;

-- ── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.testbench_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.testbench_docs    ENABLE ROW LEVEL SECURITY;

-- 成員只看得到自己那一列（網頁用來判斷「你是不是成員」）；新增、修改、刪除都沒有政策＝只有後台能做
DROP POLICY IF EXISTS "Members can see own membership" ON public.testbench_members;
CREATE POLICY "Members can see own membership"
  ON public.testbench_members FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Testbench members can read docs" ON public.testbench_docs;
CREATE POLICY "Testbench members can read docs"
  ON public.testbench_docs FOR SELECT
  TO authenticated
  USING (public.is_testbench_member());

DROP POLICY IF EXISTS "Testbench members can add docs" ON public.testbench_docs;
CREATE POLICY "Testbench members can add docs"
  ON public.testbench_docs FOR INSERT
  TO authenticated
  WITH CHECK (public.is_testbench_member());

DROP POLICY IF EXISTS "Testbench members can update docs" ON public.testbench_docs;
CREATE POLICY "Testbench members can update docs"
  ON public.testbench_docs FOR UPDATE
  TO authenticated
  USING (public.is_testbench_member())
  WITH CHECK (public.is_testbench_member());

-- ── 即時同步：一個人記一筆，其他人的畫面自動更新 ─────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'testbench_docs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.testbench_docs;
  END IF;
END;
$$;
