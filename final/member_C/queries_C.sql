-- 觀音區地方知識資料庫：C 進階 SQL 與資料庫驗證
-- 先在獨立的 guanyin_kb 資料庫匯入該版 schema.sql、data.sql。
-- 下列只有 SELECT、SHOW 與 USE，不會修改資料。
-- 與 B 的 final/queries_B.sql 一起整合成最後的 queries.sql。
USE guanyin_kb;

-- C01 查詢目的：核對 documents 與 images 同名欄位，避免 NATURAL JOIN 意外比對其他欄位。
-- 使用語法：information_schema、WHERE、IN 子查詢。
-- 對應講義：SQL 進階（結合與子查詢）。
-- 預期只有 doc_id；若不是，先檢查實際匯入的 Schema。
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

-- C02 查詢目的：查詢每篇網頁資料對應的圖片與來源。
-- 使用語法：NATURAL JOIN、WHERE、ORDER BY、LIMIT。
-- 對應講義：SQL 進階（結合與子查詢）。
-- 兩表的同名欄位為 doc_id；LIMIT 只方便畫面展示，筆數由 C03 核對。
SELECT doc_id AS 文件編號, title AS 文件標題,
       file_name AS 圖片檔名, image_url AS 圖片來源網址
FROM documents NATURAL JOIN images
WHERE doc_type = '網頁'
ORDER BY doc_id, image_id
LIMIT 20;

-- C03 查詢目的：驗證 NATURAL JOIN 與 FROM 兩表加 WHERE 等值條件的結果筆數一致。
-- 使用語法：NATURAL JOIN、WHERE 等值結合、COUNT、子查詢。
-- 對應講義：SQL 進階（結合與子查詢）。
-- 條件與 C02 一致，未加 LIMIT；相同為 1 代表兩個數字一致。
SELECT r.自然結合筆數, r.等值結合筆數,
       (r.自然結合筆數 = r.等值結合筆數) AS 筆數相同
FROM (
  SELECT
    (SELECT COUNT(*) FROM documents NATURAL JOIN images
     WHERE doc_type = '網頁') AS 自然結合筆數,
    (SELECT COUNT(*) FROM documents AS d, images AS i
     WHERE d.doc_id = i.doc_id AND d.doc_type = '網頁') AS 等值結合筆數
) AS r;

-- C04 查詢目的：找出相同主題下不同的兩篇觀音地方資料。
-- 使用語法：Self Join、別名、INNER JOIN、WHERE、ORDER BY、LIMIT。
-- 對應講義：SQL 進階（結合與子查詢）。
-- A、B 是同一張 documents 的不同角色；編號 A < B 排除自我及反向重複配對。
-- 聚焦自然景觀的草漯沙丘資料，方便實際解讀；未分類資料不會參與配對。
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

-- C05 查詢目的：合併一篇網頁的圖片及一部影片的代表畫面，對照兩種素材。
-- 使用語法：UNION ALL、ORDER BY、LIMIT。
-- 對應講義：SQL 進階（結合與子查詢）。
-- UNION ALL 保留兩邊所有資料；挑選兩個文件編號讓展示畫面同時有兩種素材。
SELECT '網頁圖片' AS 素材類型, doc_id AS 文件編號, file_name AS 檔案
FROM images
WHERE doc_id = 'extra_001'
UNION ALL
SELECT '影片畫面' AS 素材類型, doc_id AS 文件編號, frame_file AS 檔案
FROM frames
WHERE doc_id = 'page_026'
ORDER BY 文件編號, 素材類型, 檔案
LIMIT 30;

-- C06 查詢目的：找出至少有一張網頁圖片的資料。
-- 使用語法：IN 子查詢、DISTINCT、ORDER BY。
-- 對應講義：SQL 進階（結合與子查詢）。
SELECT doc_id AS 文件編號, title AS 標題
FROM documents
WHERE doc_id IN (SELECT DISTINCT doc_id FROM images)
ORDER BY doc_id;

-- C07 查詢目的：找出有字幕的影片，且每部影片只列一次。
-- 使用語法：EXISTS 關聯子查詢、ORDER BY。
-- 對應講義：SQL 進階（結合與子查詢）。
SELECT d.doc_id AS 影片編號, d.title AS 影片標題
FROM documents AS d
WHERE d.doc_type = '影片'
  AND EXISTS (SELECT 1 FROM subtitles AS s WHERE s.doc_id = d.doc_id)
ORDER BY d.doc_id;

-- C08 查詢目的：找出圖片數超過至少一個「有圖片的文件」的資料。
-- 使用語法：ANY 子查詢、COUNT、GROUP BY、HAVING。
-- 對應講義：SQL 進階（結合與子查詢）。
SELECT d.doc_id AS 文件編號, d.title AS 標題, COUNT(i.image_id) AS 圖片數
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) > ANY (
  SELECT COUNT(*) FROM images GROUP BY doc_id
)
ORDER BY 圖片數 DESC, d.doc_id
LIMIT 20;

-- C09 查詢目的：找出圖片數不低於所有「有圖片的文件」的資料，也就是圖片最多的文件。
-- 使用語法：ALL 子查詢、COUNT、GROUP BY、HAVING。
-- 對應講義：SQL 進階（結合與子查詢）。
SELECT d.doc_id AS 文件編號, d.title AS 標題, COUNT(i.image_id) AS 圖片數
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) >= ALL (
  SELECT COUNT(*) FROM images GROUP BY doc_id
)
ORDER BY d.doc_id;

-- C10 查詢目的：查詢有「白沙岬燈塔」關鍵字的文件及其分類。
-- 使用語法：兩層巢狀 IN 子查詢、LEFT JOIN、ORDER BY。
-- 對應講義：SQL 進階（結合與子查詢）。
SELECT d.doc_id AS 文件編號, d.title AS 標題, c.category_name AS 分類
FROM documents AS d LEFT JOIN categories AS c ON d.category_id = c.category_id
WHERE d.doc_id IN (
  SELECT dk.doc_id FROM doc_keywords AS dk
  WHERE dk.keyword_id IN (
    SELECT k.keyword_id FROM keywords AS k WHERE k.keyword = '白沙岬燈塔'
  )
)
ORDER BY d.doc_id;

-- C11 查詢目的：用資料庫中實際資料表列出各表欄位數。
-- 使用語法：information_schema、COUNT、GROUP BY、ORDER BY。
-- 對應講義：SQL 基礎（下）及作業的欄位數統計要求。
SELECT TABLE_NAME AS 資料表, COUNT(*) AS 欄位數
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'guanyin_kb'
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;

-- C12 查詢目的：以 COUNT(*) 查詢每張表的實際筆數及加總。
-- 使用語法：COUNT、UNION ALL、SUM、GROUP BY WITH ROLLUP。
-- 對應講義：SQL 基礎（下）、SQL 進階（結合與子查詢）。
-- 總計是所有表的資料列加總；例如一筆文件的多張圖片會分別計算。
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

-- C13 查詢目的：查詢實際資料表數。
-- 使用語法：information_schema、COUNT。
-- 對應講義：SQL 基礎（下）及作業的資料表數統計要求。
SELECT COUNT(*) AS 資料表數
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'guanyin_kb'
  AND TABLE_TYPE = 'BASE TABLE';

-- C14 查詢目的：比較每篇文章所收集圖片的平均寬度，找出圖片較多的來源。
-- 使用語法：COUNT、AVG、GROUP BY、HAVING、ORDER BY。
-- 對應講義：SQL 基礎（下）；補充 B 的聚合函數範例。
SELECT d.doc_id AS 文件編號, d.title AS 標題,
       COUNT(i.image_id) AS 圖片數, ROUND(AVG(i.width), 1) AS 平均寬度像素
FROM documents AS d JOIN images AS i ON d.doc_id = i.doc_id
GROUP BY d.doc_id, d.title
HAVING COUNT(i.image_id) >= 5
ORDER BY 圖片數 DESC, d.doc_id
LIMIT 10;

-- C15 查詢目的：以標題片段辨識已取得文件，示範從取得日期推算七天後。
-- 使用語法：MID、DATE_ADD、WHERE、ORDER BY、LIMIT。
-- 對應講義：SQL 基礎（下）；推算日期僅示範函數，不代表再次爬取。
SELECT doc_id AS 文件編號, MID(title, 1, 15) AS 標題片段,
       crawled_at AS 原取得時間,
       DATE_ADD(crawled_at, INTERVAL 7 DAY) AS 七天後日期示例
FROM documents
WHERE title IS NOT NULL AND crawl_status = 'success'
ORDER BY doc_id
LIMIT 10;
