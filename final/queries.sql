-- =====================================================================
-- 觀音區地方知識 SQL 資料庫：完整查詢集合（queries.sql）
-- 使用前請先匯入 final/schema.sql 與 final/data.sql
-- 所有查詢均為 SELECT，不會修改資料庫內容
-- 編號對照：Q01–Q06 對應截圖 B01–B06；Q07–Q21 對應截圖 c01–c15
-- =====================================================================
USE guanyin_kb;

-- =====================================================================
-- 一、SQL 基礎（上）
-- =====================================================================

-- Q01 (B01)
-- 查詢目的：找出與觀音海岸、燈塔相關的成功取得文件
-- 使用語法：SELECT、AS、DISTINCT、WHERE、LIKE、AND、OR、ORDER BY
-- 對應講義：SQL 基礎（上）
SELECT DISTINCT doc_id AS 文件編號, title AS 文件標題, doc_type AS 資料類型,
       source_name AS 來源
FROM documents
WHERE crawl_status = 'success'
  AND (title LIKE '%燈塔%' OR title LIKE '%觀音%')
ORDER BY doc_id;

-- Q02 (B02)
-- 查詢目的：找出在指定時間內取得的觀音地方資料，排除影片
-- 使用語法：WHERE、BETWEEN AND、IN、NOT、ORDER BY、LIMIT
-- 對應講義：SQL 基礎（上）
SELECT doc_id, title, crawled_at, crawl_status
FROM documents
WHERE crawled_at BETWEEN '2026-10-01 00:00:00' AND '2026-12-31 23:59:59'
  AND doc_type IN ('網頁') AND crawl_status NOT IN ('failed','unavailable')
ORDER BY crawled_at DESC
LIMIT 20;

-- Q03 (B03)
-- 查詢目的：檢查欄位缺失及未分類紀錄，協助資料品質審核
-- 使用語法：WHERE、IS NULL、OR、AS、ORDER BY、IFNULL
-- 對應講義：SQL 基礎（上）
SELECT doc_id AS 文件編號, IFNULL(title,'（無標題）') AS 文件標題,
       category_id AS 分類編號, author AS 作者, crawl_status AS 取得狀態
FROM documents
WHERE title IS NULL OR content IS NULL OR category_id IS NULL OR author IS NULL
ORDER BY doc_id;

-- =====================================================================
-- 二、SQL 基礎（下）
-- =====================================================================

-- Q04 (B04)
-- 查詢目的：統計六個子分類中的文件數（包含 0 筆的分類）
-- 使用語法：COUNT、GROUP BY、ORDER BY（輔助使用 LEFT JOIN）
-- 對應講義：SQL 基礎（下）；指定題「各分類資料筆數統計」
SELECT c.category_id AS 分類編號, c.category_name AS 分類,
       COUNT(d.doc_id) AS 文件數
FROM categories AS c
LEFT JOIN documents AS d ON c.category_id = d.category_id
WHERE c.parent_id IS NOT NULL
GROUP BY c.category_id, c.category_name
ORDER BY 文件數 DESC, c.category_id;

-- Q05 (B05)
-- 查詢目的：找出至少具有 5 張圖片的來源，觀察圖片分布
-- 使用語法：COUNT、MAX、GROUP BY、HAVING、ORDER BY、LIMIT
-- 對應講義：SQL 基礎（下）
SELECT d.doc_id AS 文件編號, d.title AS 標題,
       COUNT(i.image_id) AS 圖片數, MAX(i.width) AS 最大圖片寬度
FROM documents AS d
JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) >= 5
ORDER BY 圖片數 DESC
LIMIT 15;

-- Q06 (B06)
-- 查詢目的：分析可用文件的年份與標題，展示日期、字串及聚合函數
-- 使用語法：CONCAT、LEFT、YEAR、COUNT、MIN、MAX、GROUP BY、IFNULL
-- 對應講義：SQL 基礎（下）
SELECT YEAR(crawled_at) AS 取得年份,
       doc_type AS 資料類型,
       COUNT(*) AS 資料數,
       MIN(crawled_at) AS 最早取得時間,
       MAX(crawled_at) AS 最晚取得時間,
       CONCAT(LEFT(IFNULL(MIN(title),'未提供標題'),12),'…') AS 標題示例
FROM documents
GROUP BY YEAR(crawled_at), doc_type
ORDER BY 取得年份 DESC, 資料類型;

-- =====================================================================
-- 三、SQL 進階（結合與子查詢）：NATURAL JOIN、Self Join 與驗證
-- =====================================================================

-- Q07 (c01)
-- 查詢目的：核對 documents 與 images 同名欄位，避免 NATURAL JOIN 意外比對其他欄位
-- 使用語法：information_schema、WHERE、IN 子查詢
-- 對應講義：SQL 進階（結合與子查詢）
-- 預期結果只有 doc_id
SELECT COLUMN_NAME AS 兩表同名欄位
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'guanyin_kb'
  AND TABLE_NAME = 'documents'
  AND COLUMN_NAME IN (
    SELECT COLUMN_NAME
    FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = 'guanyin_kb'
      AND TABLE_NAME = 'images'
  );

-- Q08 (c02)
-- 查詢目的：查詢每篇網頁資料對應的圖片與來源
-- 使用語法：NATURAL JOIN、WHERE、ORDER BY、LIMIT
-- 對應講義：SQL 進階（結合與子查詢）
-- 兩表唯一同名欄位為 doc_id；LIMIT 20 僅方便展示，總筆數由 Q09 核對
SELECT doc_id AS 文件編號, title AS 文件標題,
       file_name AS 圖片檔名, image_url AS 圖片來源網址
FROM documents NATURAL JOIN images
WHERE doc_type = '網頁'
ORDER BY doc_id, image_id
LIMIT 20;

-- Q09 (c03)
-- 查詢目的：驗證 NATURAL JOIN 與 FROM 兩表加 WHERE 等值條件的結果筆數一致
-- 使用語法：NATURAL JOIN、WHERE 等值結合、COUNT、子查詢
-- 對應講義：SQL 進階（結合與子查詢）
SELECT r.自然結合筆數, r.等值結合筆數,
       (r.自然結合筆數 = r.等值結合筆數) AS 筆數相同
FROM (
  SELECT
    (SELECT COUNT(*) FROM documents NATURAL JOIN images
     WHERE doc_type = '網頁') AS 自然結合筆數,
    (SELECT COUNT(*) FROM documents AS d, images AS i
     WHERE d.doc_id = i.doc_id AND d.doc_type = '網頁') AS 等值結合筆數
) AS r;

-- Q10 (c04)
-- 查詢目的：找出相同主題下不同的兩篇觀音地方資料（草漯沙丘範例）
-- 使用語法：Self Join、別名、INNER JOIN、WHERE、ORDER BY、LIMIT
-- 對應講義：SQL 進階（結合與子查詢）
-- A、B 為同一張 documents 表的兩個角色；A.doc_id < B.doc_id 排除自我與反向重複配對
SELECT c.category_name AS 分類,
       A.doc_id AS 文件A編號, A.title AS 文件A標題,
       B.doc_id AS 文件B編號, B.title AS 文件B標題
FROM documents AS A
JOIN documents AS B ON A.category_id = B.category_id
JOIN categories AS c ON c.category_id = A.category_id
WHERE A.doc_id < B.doc_id
  AND c.category_name = '自然景觀'
  AND A.title LIKE '%草漯沙丘%' AND B.title LIKE '%草漯沙丘%'
ORDER BY c.category_id, A.doc_id, B.doc_id
LIMIT 20;

-- =====================================================================
-- 四、SQL 進階（結合與子查詢）：UNION ALL 與子查詢
-- =====================================================================

-- Q11 (c05)
-- 查詢目的：合併一篇網頁的圖片及一部影片的代表畫面，對照兩種素材
-- 使用語法：UNION ALL、ORDER BY、LIMIT
-- 對應講義：SQL 進階（結合與子查詢）
SELECT '網頁圖片' AS 素材類型, doc_id AS 文件編號, file_name AS 檔案
FROM images
WHERE doc_id = 'extra_001'
UNION ALL
SELECT '影片畫面' AS 素材類型, doc_id AS 文件編號, frame_file AS 檔案
FROM frames
WHERE doc_id = 'page_026'
ORDER BY 文件編號, 素材類型, 檔案
LIMIT 30;

-- Q12 (c06)
-- 查詢目的：找出至少有一張網頁圖片的資料
-- 使用語法：IN 子查詢、DISTINCT、ORDER BY
-- 對應講義：SQL 進階（結合與子查詢）
SELECT doc_id AS 文件編號, title AS 標題
FROM documents
WHERE doc_id IN (SELECT DISTINCT doc_id FROM images)
ORDER BY doc_id;

-- Q13 (c07)
-- 查詢目的：找出有字幕的影片，且每部影片只列一次
-- 使用語法：EXISTS 關聯子查詢、ORDER BY
-- 對應講義：SQL 進階（結合與子查詢）
SELECT d.doc_id AS 影片編號, d.title AS 影片標題
FROM documents AS d
WHERE d.doc_type = '影片'
  AND EXISTS (SELECT 1 FROM subtitles AS s WHERE s.doc_id = d.doc_id)
ORDER BY d.doc_id;

-- Q14 (c08)
-- 查詢目的：找出圖片數超過至少一個「有圖片的文件」的資料
-- 使用語法：ANY 子查詢、COUNT、GROUP BY、HAVING
-- 對應講義：SQL 進階（結合與子查詢）
SELECT d.doc_id AS 文件編號, d.title AS 標題, COUNT(i.image_id) AS 圖片數
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) > ANY (
  SELECT COUNT(*) FROM images GROUP BY doc_id
)
ORDER BY 圖片數 DESC, d.doc_id
LIMIT 20;

-- Q15 (c09)
-- 查詢目的：找出圖片數不低於所有「有圖片的文件」的資料（圖片最多的文件）
-- 使用語法：ALL 子查詢、COUNT、GROUP BY、HAVING
-- 對應講義：SQL 進階（結合與子查詢）
SELECT d.doc_id AS 文件編號, d.title AS 標題, COUNT(i.image_id) AS 圖片數
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) >= ALL (
  SELECT COUNT(*) FROM images GROUP BY doc_id
)
ORDER BY d.doc_id;

-- Q16 (c10)
-- 查詢目的：查詢有「白沙岬燈塔」關鍵字的文件及其分類
-- 使用語法：兩層巢狀 IN 子查詢、LEFT JOIN、ORDER BY
-- 對應講義：SQL 進階（結合與子查詢）
SELECT d.doc_id AS 文件編號, d.title AS 標題, c.category_name AS 分類
FROM documents AS d LEFT JOIN categories AS c ON d.category_id = c.category_id
WHERE d.doc_id IN (
  SELECT dk.doc_id FROM doc_keywords AS dk
  WHERE dk.keyword_id IN (
    SELECT k.keyword_id FROM keywords AS k WHERE k.keyword = '白沙岬燈塔'
  )
)
ORDER BY d.doc_id;

-- =====================================================================
-- 五、資料庫規模統計與補充函數查詢
-- =====================================================================

-- Q17 (c11)
-- 查詢目的：查詢各資料表的實際欄位數
-- 使用語法：information_schema、COUNT、GROUP BY、ORDER BY
-- 對應講義：SQL 基礎（下）
SELECT TABLE_NAME AS 資料表, COUNT(*) AS 欄位數
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'guanyin_kb'
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;

-- Q18 (c12)
-- 查詢目的：以 COUNT(*) 查詢每張表的實際筆數與總計
-- 使用語法：COUNT、UNION ALL、SUM、GROUP BY WITH ROLLUP
-- 對應講義：SQL 基礎（下）、SQL 進階（結合與子查詢）
SELECT IFNULL(表名, '全部資料表合計') AS 資料表, SUM(筆數) AS 筆數
FROM (
  SELECT 'categories' AS 表名, COUNT(*) AS 筆數 FROM categories
  UNION ALL SELECT 'documents', COUNT(*) FROM documents
  UNION ALL SELECT 'images', COUNT(*) FROM images
  UNION ALL SELECT 'frames', COUNT(*) FROM frames
  UNION ALL SELECT 'subtitles', COUNT(*) FROM subtitles
  UNION ALL SELECT 'keywords', COUNT(*) FROM keywords
  UNION ALL SELECT 'doc_keywords', COUNT(*) FROM doc_keywords
  UNION ALL SELECT 'doc_similarity', COUNT(*) FROM doc_similarity
) AS counts_by_table
GROUP BY 表名 WITH ROLLUP;

-- Q19 (c13)
-- 查詢目的：查詢實際資料表總數
-- 使用語法：information_schema、COUNT
-- 對應講義：SQL 基礎（下）
SELECT COUNT(*) AS 資料表數
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'guanyin_kb'
  AND TABLE_TYPE = 'BASE TABLE';

-- Q20 (c14)
-- 查詢目的：比較每篇文章所收集圖片的平均寬度，找出圖片較多的來源
-- 使用語法：COUNT、AVG、ROUND、GROUP BY、HAVING、ORDER BY
-- 對應講義：SQL 基礎（下）
SELECT d.doc_id AS 文件編號, d.title AS 標題,
       COUNT(i.image_id) AS 圖片數, ROUND(AVG(i.width), 1) AS 平均寬度像素
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) >= 5
ORDER BY 圖片數 DESC, d.doc_id
LIMIT 10;

-- Q21 (c15)
-- 查詢目的：以標題片段辨識已取得文件，示範從取得時間推算七天後
-- 使用語法：MID、DATE_ADD、WHERE、ORDER BY、LIMIT
-- 對應講義：SQL 基礎（下）
SELECT doc_id AS 文件編號, MID(title, 1, 15) AS 標題片段,
       crawled_at AS 原取得時間,
       DATE_ADD(crawled_at, INTERVAL 7 DAY) AS 七天後日期示例
FROM documents
WHERE title IS NOT NULL AND crawl_status = 'success'
ORDER BY doc_id
LIMIT 10;
