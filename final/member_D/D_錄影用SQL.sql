-- =====================================================================
-- 錄影用 SQL 小抄（照手機版講稿第 4、5 頁順序，直接複製貼上執行）
-- =====================================================================
USE guanyin_kb;

-- 【第 4 頁】1. Q19：資料表總數（預期 8 張）
SELECT COUNT(*) AS 資料表數
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'guanyin_kb'
  AND TABLE_TYPE = 'BASE TABLE';

-- 【第 4 頁】2. Q17：各表欄位數（預期合計 45）
SELECT TABLE_NAME AS 資料表, COUNT(*) AS 欄位數
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'guanyin_kb'
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;

-- 【第 4 頁】3. Q18：各表筆數與總計（預期合計 5,239）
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

-- 【第 5 頁】4. Q07：確認 documents 與 images 同名欄位（預期只有 doc_id）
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

-- 【第 5 頁】5. Q08：NATURAL JOIN 查詢（顯示前 20 筆）
SELECT doc_id AS 文件編號, title AS 文件標題,
       file_name AS 圖片檔名, image_url AS 圖片來源網址
FROM documents NATURAL JOIN images
WHERE doc_type = '網頁'
ORDER BY doc_id, image_id
LIMIT 20;

-- 【第 5 頁】6. Q09：NATURAL JOIN 與 WHERE 等值筆數核對（預期皆為 634，筆數相同 = 1）
SELECT r.自然結合筆數, r.等值結合筆數,
       (r.自然結合筆數 = r.等值結合筆數) AS 筆數相同
FROM (
  SELECT
    (SELECT COUNT(*) FROM documents NATURAL JOIN images
     WHERE doc_type = '網頁') AS 自然結合筆數,
    (SELECT COUNT(*) FROM documents AS d, images AS i
     WHERE d.doc_id = i.doc_id AND d.doc_type = '網頁') AS 等值結合筆數
) AS r;

-- 【第 5 頁】7. Q10：Self Join 草漯沙丘（預期 3 組配對）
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
