-- B 組員：SQL 基礎（上）三題＋基礎（下）三題
-- 使用前：先匯入 A 的 final/schema.sql、final/data.sql
-- 注意：這些語法以 A 在 2026-12-17 上傳的 8 表 Schema 為準。
USE guanyin_kb;

-- B01 查詢目的：找出與觀音海岸、燈塔相關的成功取得文件
-- 使用語法：SELECT、AS、DISTINCT、WHERE、LIKE、AND、OR、ORDER BY
-- 對應講義：SQL 基礎（上）
SELECT DISTINCT doc_id AS 文件編號, title AS 文件標題, doc_type AS 資料類型,
       source_name AS 來源
FROM documents
WHERE crawl_status = 'success'
  AND (title LIKE '%燈塔%' OR title LIKE '%觀音%')
ORDER BY doc_id;

-- B02 查詢目的：找出在指定時間內取得的觀音地方資料，排除影片
-- 使用語法：WHERE、BETWEEN AND、IN、NOT、ORDER BY、LIMIT
-- 對應講義：SQL 基礎（上）
SELECT doc_id, title, crawled_at, crawl_status
FROM documents
WHERE crawled_at BETWEEN '2026-10-01 00:00:00' AND '2026-12-31 23:59:59'
  AND doc_type IN ('網頁') AND crawl_status NOT IN ('failed','unavailable')
ORDER BY crawled_at DESC
LIMIT 20;

-- B03 查詢目的：檢查欄位缺失及未分類紀錄，協助資料品質審核
-- 使用語法：WHERE、IS NULL、OR、AS、ORDER BY
-- 對應講義：SQL 基礎（上）
SELECT doc_id AS 文件編號, IFNULL(title,'（無標題）') AS 文件標題,
       category_id AS 分類編號, author AS 作者, crawl_status AS 取得狀態
FROM documents
WHERE title IS NULL OR content IS NULL OR category_id IS NULL OR author IS NULL
ORDER BY doc_id;

-- B04 查詢目的：統計六個子分類中的文件數（包含 0 筆的分類）
-- 使用語法：COUNT、GROUP BY、ORDER BY（輔助使用 LEFT JOIN）
-- 對應講義：SQL 基礎（下）；教授指定「各分類資料筆數統計」
SELECT c.category_id AS 分類編號, c.category_name AS 分類,
       COUNT(d.doc_id) AS 文件數
FROM categories AS c
LEFT JOIN documents AS d ON c.category_id = d.category_id
WHERE c.parent_id IS NOT NULL
GROUP BY c.category_id, c.category_name
ORDER BY 文件數 DESC, c.category_id;

-- B05 查詢目的：找出至少具有 5 張圖片的來源，觀察圖片分布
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

-- B06 查詢目的：分析可用文件的年份與標題，展示日期、字串及聚合函數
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
