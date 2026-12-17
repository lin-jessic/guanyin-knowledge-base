# 期末作業：觀音區地方知識 SQL 資料庫（A：資料庫設計與建置）

把期中爬蟲成果（`output/index.jsonl`、`output/video_multimodal/`）轉成 MySQL 關聯式資料庫。
期中的程式與 `output/` 都沒有修改。

## 檔案說明

| 檔案 | 用途 |
|---|---|
| `schema.sql` | 建立資料庫 `guanyin_kb` 與 8 張資料表（含 PK、FK、分類資料），可重複執行 |
| `import_data.py` | 讀期中成果與人工分類表，清洗後產生 `data.sql` |
| `data.sql` | 由 `import_data.py` 產生的資料（**不要手動修改**，要改就改來源後重跑） |
| `make_category_review.py` | 產生人工分類審核表 `data/category_review.csv` |
| `../data/category_review.csv` | 人工分類審核表，`import_data.py` 以其中的「最終分類」為準 |

## 怎麼建立資料庫

1. phpMyAdmin →「匯入」→ `final/schema.sql`
   （若沒有建立資料庫的權限：刪掉檔案開頭的 `CREATE DATABASE`、`USE` 兩行，先點選自己的資料庫再匯入）
2. phpMyAdmin →「匯入」→ `final/data.sql`
3. 檢查：

```sql
SELECT COUNT(*) FROM documents;                      -- 77
SELECT COUNT(*) FROM subtitles;                      -- 3849
SELECT COUNT(*) FROM documents NATURAL JOIN images;  -- 634
```

## 資料來源有變動時（例如分類審核表填好了）

```powershell
python final/import_data.py    # 重新產生 data.sql
```

再到 phpMyAdmin 匯入 `data.sql` 即可（會先清空舊資料，不會重複）。
`schema.sql` 只有在表格結構改變時才需要重新匯入。

## 資料表與筆數

| 資料表 | 筆數 | 主鍵 | 外來鍵 | 說明 |
|---|---:|---|---|---|
| categories | 9 | category_id | parent_id → categories | 3 大類＋6 子類，Self Join 用 |
| documents | 77 | doc_id | category_id → categories | 網頁 67、影片 10；沿用期中 id（如 page_001） |
| images | 634 | image_id | doc_id → documents | 網頁圖片 |
| frames | 40 | frame_id | doc_id → documents | 影片代表畫面 |
| subtitles | 3,849 | seg_id | doc_id → documents | 影片字幕，一段一筆 |
| keywords | 273 | keyword_id | — | 關鍵字 |
| doc_keywords | 350 | (doc_id, keyword_id) | 兩者皆是 | 文件與關鍵字多對多 |
| doc_similarity | 7 | (doc_id, similar_doc_id) | 兩者皆 → documents | 內容相似的文件對，Self Join 用 |
| **合計** | **5,239** | | | |

分類（`categories`）：

| 大類 | 子類 |
|---|---|
| 自然環境 (1) | 自然景觀 (11)、生態保育 (12) |
| 人文歷史 (2) | 歷史文化 (21)、宗教信仰 (22) |
| 產業觀光 (3) | 觀光景點 (31)、地方產業 (32) |

文件只掛在子類；`category_id` 為 NULL 表示未分類（目前 7 筆，含爬取失敗的 extra_004）。

### 設計注意事項

- **NATURAL JOIN**：`title`、`source_url`、`crawled_at` 只出現在 `documents`；圖片網址叫 `image_url`、畫面檔名叫 `frame_file`。
  因此 `documents` 與 `images` / `frames` / `subtitles` / `doc_keywords` 做 NATURAL JOIN 時只會以 `doc_id` 結合，
  `documents` 與 `categories` 只會以 `category_id` 結合。已驗證 NATURAL JOIN 與 `WHERE d.doc_id = i.doc_id` 筆數相同（634）。
- **Self Join**：可用 `categories`（子類 ↔ 大類）或 `doc_similarity` 搭配 `documents A, documents B`。
  `doc_similarity` 每對只存一次（`doc_id < similar_doc_id`，有 CHECK 限制）。
- 影片時間統一為 `TIME`（`HH:MM:SS`），另存秒數欄位（`time_seconds`、`start_sec`、`end_sec`）方便排序與計算。

## 匯入時做的清洗（可用於清洗前後對照）

| 清洗項目 | 數量 |
|---|---:|
| 空字串 → NULL：author | 60 |
| 空字串 → NULL：圖片 caption | 230 |
| 空字串 → NULL：published_at | 52 |
| 空字串 → NULL：crawl_reason | 76 |
| 空字串 → NULL：content / title | 2 / 1 |
| 日期只有年月日，補 00:00:00 | 10 |
| UTC 等其他時區轉為台灣時間 | 8 |
| 相似文章 A→B、B→A 合併為一對 | 7 |
| 移除 BOM、零寬字元等隱形字元 | 21 個 |
| 影片時間點 `00:05` → `00:00:05` | 全部 |
| 期中圖片清單拆成網頁圖片（634）與影片畫面（40） | — |

（數字由 `python final/import_data.py` 執行時印出，資料有變動時以最新輸出為準。）

## 接下來需要其他組員處理的事

### B：人工分類審核（資料庫會用到）

1. 用 Excel 開 `data/category_review.csv`，逐筆看「標題」「內容前 150 字」：
   - 同意程式分類：「最終分類」不用動
   - 不同意或空白：在「最終分類」填 `自然景觀、生態保育、歷史文化、宗教信仰、觀光景點、地方產業` 其中之一（名稱要完全一樣），並在「修改原因」寫原因
   - 無法判斷或不屬於任何類（例如爬取失敗的 extra_004）：留空 = 未分類
2. 目前空白、一定要看的 7 筆：page_008（甘泉寺）、extra_003、extra_004、extra_005、extra_041（觀新藻礁）、extra_043、extra_044（蓮花季，兩筆要一致）
3. 存檔時保持 CSV 格式，交給 A 重跑 `import_data.py`。程式會印出「人工分類與程式分類不同：X 筆」，可寫進 PDF。

### 已知資料問題（B 在影片／PDF 說明限制時會用到）

- **標題不正確**：許多觀光頁的標題是網站名稱「桃園觀光導覽網」而不是景點名稱，Self Join 結果會出現「桃園觀光導覽網 ↔ 桃園觀光導覽網」。
  若要修正，請在 `category_review.csv` 最右邊新增一欄「修正標題」填入正確名稱，並告知 A 修改 `import_data.py` 讀取。
- **字幕品質**：3,849 段字幕中 2,838 段是 Whisper 自動辨識、1,011 段是 YouTube 字幕，全部標記為未校對（`is_verified = 0`），
  自動辨識有不少錯字（例如「石門水庫」被辨識成「師妹水庫」）。另有 3 支影片（extra_041、043、044）沒有字幕。

### C：開始寫查詢

不用等分類審核，現在就可以照上面的步驟匯入資料庫，依 `schema.sql` 的欄位名稱寫 `final/queries.sql`。
B 改完分類後各分類的筆數會變，截圖請在最終版資料匯入後再拍。
