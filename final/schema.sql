-- =====================================================================
-- 觀音區地方知識資料庫  schema.sql
-- 適用：MySQL 8.0 / MariaDB 10.4 以上（phpMyAdmin 匯入）
-- 字元集：utf8mb4（避免中文、emoji 亂碼）
-- 可重複執行：會先刪除舊表再重建
-- =====================================================================

-- 若學校/伺服器不允許建立資料庫，刪掉下面兩行，
-- 改在 phpMyAdmin 左側先點選自己的資料庫再匯入。
CREATE DATABASE IF NOT EXISTS guanyin_kb
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE guanyin_kb;

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS doc_similarity, doc_keywords, keywords,
                     subtitles, frames, images, documents, categories;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- 1. categories  分類（兩層：大類 → 子類），parent_id 供 Self Join
-- ---------------------------------------------------------------------
CREATE TABLE categories (
  category_id    INT          NOT NULL,
  category_name  VARCHAR(20)  NOT NULL,
  parent_id      INT          NULL COMMENT '上層分類；大類為 NULL',
  PRIMARY KEY (category_id),
  UNIQUE KEY uq_category_name (category_name),
  CONSTRAINT fk_category_parent FOREIGN KEY (parent_id)
    REFERENCES categories (category_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO categories (category_id, category_name, parent_id) VALUES
  (1,  '自然環境', NULL),
  (2,  '人文歷史', NULL),
  (3,  '產業觀光', NULL),
  (11, '自然景觀', 1),
  (12, '生態保育', 1),
  (21, '歷史文化', 2),
  (22, '宗教信仰', 2),
  (31, '觀光景點', 3),
  (32, '地方產業', 3);

-- ---------------------------------------------------------------------
-- 2. documents  網頁與影片（每筆保留原始網址與取得時間）
--    category_id 為 NULL = 未分類（含爬取失敗的資料）
-- ---------------------------------------------------------------------
CREATE TABLE documents (
  doc_id        VARCHAR(20)   NOT NULL COMMENT '沿用期中 id，如 page_001',
  category_id   INT           NULL,
  doc_type      ENUM('網頁','影片') NOT NULL,
  title         VARCHAR(255)  NULL,
  source_url    VARCHAR(500)  NOT NULL,
  source_name   VARCHAR(100)  NULL COMMENT '網站網域或影片頻道',
  author        VARCHAR(100)  NULL,
  published_at  DATETIME      NULL,
  content       MEDIUMTEXT    NULL,
  crawl_status  ENUM('success','failed','unavailable','pending') NOT NULL,
  crawl_reason  VARCHAR(255)  NULL COMMENT '失敗或無法存取的原因',
  crawled_at    DATETIME      NOT NULL COMMENT '取得時間（台灣時間）',
  PRIMARY KEY (doc_id),
  KEY idx_doc_category (category_id),
  CONSTRAINT fk_doc_category FOREIGN KEY (category_id)
    REFERENCES categories (category_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 3. images  網頁圖片（不含影片畫面）
--    注意：欄位不叫 source_url/title，避免與 documents NATURAL JOIN 時誤配
-- ---------------------------------------------------------------------
CREATE TABLE images (
  image_id   INT           NOT NULL AUTO_INCREMENT,
  doc_id     VARCHAR(20)   NOT NULL,
  file_name  VARCHAR(100)  NOT NULL COMMENT 'output/images/ 下的檔名',
  image_url  VARCHAR(1000) NULL     COMMENT '圖片原始網址',
  caption    VARCHAR(500)  NULL,
  width      INT           NULL,
  height     INT           NULL,
  PRIMARY KEY (image_id),
  UNIQUE KEY uq_image_file (file_name),
  CONSTRAINT fk_image_doc FOREIGN KEY (doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 4. frames  影片代表畫面
-- ---------------------------------------------------------------------
CREATE TABLE frames (
  frame_id      INT           NOT NULL AUTO_INCREMENT,
  doc_id        VARCHAR(20)   NOT NULL,
  time_point    TIME          NOT NULL COMMENT '格式 00:02:35',
  time_seconds  DECIMAL(8,2)  NOT NULL,
  frame_file    VARCHAR(100)  NOT NULL,
  description   VARCHAR(500)  NULL,
  PRIMARY KEY (frame_id),
  UNIQUE KEY uq_frame_file (frame_file),
  CONSTRAINT fk_frame_doc FOREIGN KEY (doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 5. subtitles  影片字幕，依時間段一段一筆
-- ---------------------------------------------------------------------
CREATE TABLE subtitles (
  seg_id           INT           NOT NULL AUTO_INCREMENT,
  doc_id           VARCHAR(20)   NOT NULL,
  start_time       TIME          NOT NULL,
  end_time         TIME          NOT NULL,
  start_sec        DECIMAL(8,2)  NOT NULL,
  end_sec          DECIMAL(8,2)  NOT NULL,
  subtitle_text    VARCHAR(1000) NOT NULL,
  subtitle_source  VARCHAR(20)   NULL COMMENT 'youtube_cc / whisper 等',
  is_verified      TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '是否人工校對',
  PRIMARY KEY (seg_id),
  KEY idx_sub_doc_time (doc_id, start_sec),
  CONSTRAINT fk_sub_doc FOREIGN KEY (doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 6. keywords  關鍵字
-- ---------------------------------------------------------------------
CREATE TABLE keywords (
  keyword_id  INT          NOT NULL AUTO_INCREMENT,
  keyword     VARCHAR(50)  NOT NULL,
  PRIMARY KEY (keyword_id),
  UNIQUE KEY uq_keyword (keyword)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 7. doc_keywords  文件與關鍵字（多對多）
-- ---------------------------------------------------------------------
CREATE TABLE doc_keywords (
  doc_id      VARCHAR(20)  NOT NULL,
  keyword_id  INT          NOT NULL,
  PRIMARY KEY (doc_id, keyword_id),
  CONSTRAINT fk_dk_doc FOREIGN KEY (doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE,
  CONSTRAINT fk_dk_keyword FOREIGN KEY (keyword_id)
    REFERENCES keywords (keyword_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 8. doc_similarity  內容相似的文件對（Self Join 情境之二）
--    每對只存一次：doc_id < similar_doc_id
-- ---------------------------------------------------------------------
CREATE TABLE doc_similarity (
  doc_id            VARCHAR(20)   NOT NULL,
  similar_doc_id    VARCHAR(20)   NOT NULL,
  cosine            DECIMAL(4,3)  NOT NULL COMMENT '餘弦相似度 0~1',
  similarity_level  VARCHAR(30)   NULL,
  PRIMARY KEY (doc_id, similar_doc_id),
  CONSTRAINT chk_pair_order CHECK (doc_id < similar_doc_id),
  CONSTRAINT fk_sim_a FOREIGN KEY (doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE,
  CONSTRAINT fk_sim_b FOREIGN KEY (similar_doc_id)
    REFERENCES documents (doc_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
