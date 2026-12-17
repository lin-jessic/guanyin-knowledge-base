"""期末作業（A）：把期中成果轉成 MySQL 匯入檔 final/data.sql

用法（在專案根目錄）：
    python final/import_data.py

讀取：
    output/index.jsonl                 文件、圖片、影片畫面、關鍵字、相似文章
    output/video_multimodal/*.json     影片字幕（依時間段）
    data/category_review.csv           人工確認後的最終分類（以此為準）
輸出：
    final/data.sql                     先匯入 schema.sql，再匯入這個檔案

清洗規則（同時印出統計，給清洗前後對照使用）：
    1. 空字串 → NULL
    2. 日期時間統一轉成台灣時間 DATETIME（YYYY-MM-DD HH:MM:SS）
    3. 影片時間點統一為 TIME（HH:MM:SS），另存秒數
    4. 移除 BOM、零寬字元等看不見的雜訊字元，非斷行空白（\\xa0）改成一般空白
    5. 相似文章 A→B、B→A 合併成一對，只存 doc_id < similar_doc_id
    6. 關鍵字去重後建表，文件與關鍵字以多對多關聯
"""
from __future__ import annotations

import csv
import json
import re
import sys
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INDEX = ROOT / "output" / "index.jsonl"
VIDEO_DIR = ROOT / "output" / "video_multimodal"
REVIEW = ROOT / "data" / "category_review.csv"
OUT = ROOT / "final" / "data.sql"

TW = timezone(timedelta(hours=8))

# 必須與 schema.sql 的 categories 一致（只有子類可以掛文件）
CATEGORY_IDS = {
    "自然景觀": 11, "生態保育": 12,
    "歷史文化": 21, "宗教信仰": 22,
    "觀光景點": 31, "地方產業": 32,
}
DOC_TYPE = {"web": "網頁", "video": "影片"}

stats: Counter = Counter()   # 清洗統計
INVISIBLE = re.compile("[\ufeff\u200b\u200c\u200d\u2060]")


# ---------------------------------------------------------------- 清洗工具
def clean_text(value, field: str = ""):
    """去除看不見的字元；空字串 → None。"""
    if value is None:
        stats[f"NULL（原本就缺）:{field}"] += 1
        return None
    s = str(value)
    n = len(INVISIBLE.findall(s))
    if n:
        stats["移除隱形字元（個）"] += n
        s = INVISIBLE.sub("", s)
    if "\xa0" in s:
        stats["非斷行空白改一般空白（個）"] += s.count("\xa0")
        s = s.replace("\xa0", " ")
    s = s.strip()
    if s == "":
        stats[f"空字串→NULL:{field}"] += 1
        return None
    return s


def to_datetime(value, field: str):
    """各種 ISO 格式 → 台灣時間 'YYYY-MM-DD HH:MM:SS'；只有日期的補 00:00:00。"""
    s = clean_text(value, field)
    if s is None:
        return None
    s2 = s.replace("Z", "+00:00")
    try:
        dt = datetime.fromisoformat(s2)
    except ValueError:
        stats[f"日期無法解析→NULL:{field}"] += 1
        return None
    if dt.tzinfo is not None:
        dt = dt.astimezone(TW).replace(tzinfo=None)
        if not s.endswith("+08:00"):
            stats[f"時區轉為台灣時間:{field}"] += 1
    if len(s) == 10:
        stats[f"只有日期，補 00:00:00:{field}"] += 1
    return dt.strftime("%Y-%m-%d %H:%M:%S")


def sec_to_time(sec: float) -> str:
    """秒數 → 'HH:MM:SS'（無條件捨去小數）。"""
    total = int(sec)
    return f"{total // 3600:02d}:{total % 3600 // 60:02d}:{total % 60:02d}"


# ---------------------------------------------------------------- SQL 工具
def sql_value(v) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return repr(round(v, 3)) if isinstance(v, float) else str(v)
    s = (str(v).replace("\\", "\\\\").replace("'", "\\'")
         .replace("\n", "\\n").replace("\r", "\\r")
         .replace("\x00", "\\0").replace("\x1a", "\\Z"))
    return f"'{s}'"


def insert_block(table: str, cols: list[str], rows: list[tuple], batch: int = 200) -> str:
    if not rows:
        return f"-- {table}：無資料\n"
    out = [f"-- {table}：{len(rows)} 筆"]
    for i in range(0, len(rows), batch):
        chunk = rows[i:i + batch]
        values = ",\n".join("(" + ", ".join(sql_value(v) for v in r) + ")" for r in chunk)
        out.append(f"INSERT INTO {table} ({', '.join(cols)}) VALUES\n{values};")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- 讀資料
def load_categories() -> dict[str, int | None]:
    """讀人工分類審核表：doc_id → category_id（空白 = 未分類 None）。"""
    if not REVIEW.exists():
        sys.exit(f"找不到 {REVIEW}，請先執行 python final/make_category_review.py")
    result, bad = {}, []
    with REVIEW.open(encoding="utf-8-sig", newline="") as f:
        reader = csv.reader(f)
        next(reader, None)
        for r in reader:
            if not r:
                continue
            doc_id, final = r[0].strip(), r[8].strip()
            if final == "":
                result[doc_id] = None
            elif final in CATEGORY_IDS:
                result[doc_id] = CATEGORY_IDS[final]
            else:
                bad.append(f"{doc_id}：「{final}」")
    if bad:
        sys.exit("category_review.csv 有無效的最終分類（只能填 "
                 + "、".join(CATEGORY_IDS) + " 或留空）：\n  " + "\n  ".join(bad))
    return result


def main() -> None:
    docs = [json.loads(line) for line in INDEX.open(encoding="utf-8") if line.strip()]
    cats = load_categories()

    doc_rows, image_rows, frame_rows = [], [], []
    kw_ids: dict[str, int] = {}
    dk_rows: set[tuple] = set()
    sim_pairs: dict[tuple, tuple] = {}
    changed_category = 0

    for d in docs:
        doc_id = d["id"]
        if doc_id not in cats:
            sys.exit(f"{doc_id} 不在 category_review.csv，請重跑 make_category_review.py")
        cat = cats[doc_id]
        program = (d.get("topics") or {}).get("primary") or None
        if CATEGORY_IDS.get(program) != cat:
            changed_category += 1

        doc_rows.append((
            doc_id, cat, DOC_TYPE[d["type"]],
            clean_text(d.get("title"), "title"),
            clean_text(d.get("source_url"), "source_url"),
            clean_text(d.get("source_name"), "source_name"),
            clean_text(d.get("author"), "author"),
            to_datetime(d.get("published_at"), "published_at"),
            clean_text(d.get("content"), "content"),
            d["crawl_status"],
            clean_text(d.get("crawl_reason"), "crawl_reason"),
            to_datetime(d.get("crawled_at"), "crawled_at"),
        ))

        for img in d.get("images") or []:
            file_name = Path(img.get("file") or img.get("path")).name
            if img.get("kind") == "video_frame":
                sec = float(img["seconds"])
                frame_rows.append((len(frame_rows) + 1, doc_id, sec_to_time(sec), round(sec, 2),
                                   file_name, clean_text(img.get("description"), "frame.description")))
            else:
                image_rows.append((len(image_rows) + 1, doc_id, file_name,
                                   clean_text(img.get("source_url"), "image_url"),
                                   clean_text(img.get("caption"), "caption"),
                                   img.get("width"), img.get("height")))

        for kw in d.get("keywords") or []:
            kw = clean_text(kw, "keyword")
            if kw is None:
                continue
            if kw not in kw_ids:
                kw_ids[kw] = len(kw_ids) + 1
            dk_rows.add((doc_id, kw_ids[kw]))

        for s in d.get("similar_to") or []:
            a, b = sorted((doc_id, s["id"]))
            if (a, b) in sim_pairs:
                stats["相似文章 A→B／B→A 合併（對）"] += 1
            sim_pairs[(a, b)] = (a, b, round(float(s["cosine"]), 3), s.get("level"))

    # 字幕：依時間段一段一筆
    doc_ids = {d["id"] for d in docs}
    sub_rows = []
    for p in sorted(VIDEO_DIR.glob("*.json")):
        if p.name == "summary.json":
            continue
        v = json.loads(p.read_text(encoding="utf-8"))
        if v["id"] not in doc_ids:
            stats["字幕檔找不到對應文件（略過）"] += 1
            continue
        for seg in v.get("subtitle_segments") or []:
            text = clean_text(seg.get("text"), "subtitle_text")
            if text is None:
                continue
            st, en = float(seg["start_seconds"]), float(seg["end_seconds"])
            sub_rows.append((len(sub_rows) + 1, v["id"], sec_to_time(st), sec_to_time(en),
                             round(st, 2), round(en, 2), text, seg.get("source"),
                             bool(seg.get("verified"))))

    # ---------------------------------------------------------- 輸出
    parts = [
        "-- =====================================================================",
        "-- 觀音區地方知識資料庫  data.sql（由 final/import_data.py 產生，請勿手動修改）",
        f"-- 產生時間：{datetime.now(TW):%Y-%m-%d %H:%M:%S}",
        "-- 先匯入 schema.sql 再匯入本檔",
        "-- =====================================================================",
        "SET NAMES utf8mb4;",
        "SET FOREIGN_KEY_CHECKS = 0;",
        "DELETE FROM doc_similarity; DELETE FROM doc_keywords; DELETE FROM keywords;",
        "DELETE FROM subtitles; DELETE FROM frames; DELETE FROM images; DELETE FROM documents;",
        "SET FOREIGN_KEY_CHECKS = 1;",
        "",
        insert_block("documents", ["doc_id", "category_id", "doc_type", "title", "source_url",
                                   "source_name", "author", "published_at", "content",
                                   "crawl_status", "crawl_reason", "crawled_at"], doc_rows, batch=20),
        insert_block("images", ["image_id", "doc_id", "file_name", "image_url", "caption",
                                "width", "height"], image_rows),
        insert_block("frames", ["frame_id", "doc_id", "time_point", "time_seconds",
                                "frame_file", "description"], frame_rows),
        insert_block("subtitles", ["seg_id", "doc_id", "start_time", "end_time", "start_sec",
                                   "end_sec", "subtitle_text", "subtitle_source", "is_verified"],
                     sub_rows),
        insert_block("keywords", ["keyword_id", "keyword"],
                     [(i, k) for k, i in kw_ids.items()]),
        insert_block("doc_keywords", ["doc_id", "keyword_id"], sorted(dk_rows)),
        insert_block("doc_similarity", ["doc_id", "similar_doc_id", "cosine", "similarity_level"],
                     sorted(sim_pairs.values())),
    ]
    OUT.write_text("\n".join(parts), encoding="utf-8")

    counts = {
        "categories": len(CATEGORY_IDS) + 3, "documents": len(doc_rows),
        "images": len(image_rows), "frames": len(frame_rows), "subtitles": len(sub_rows),
        "keywords": len(kw_ids), "doc_keywords": len(dk_rows), "doc_similarity": len(sim_pairs),
    }
    print(f"已輸出 {OUT}（{OUT.stat().st_size / 1024 / 1024:.1f} MB）\n")
    print("各表預計筆數：")
    for k, v in counts.items():
        print(f"  {k:<15}{v:>6}")
    print(f"  {'合計':<13}{sum(counts.values()):>6}\n")
    print(f"人工分類與程式分類不同：{changed_category} 筆；"
          f"未分類（category_id = NULL）：{sum(1 for r in doc_rows if r[1] is None)} 筆\n")
    print("清洗統計：")
    for k, v in sorted(stats.items()):
        print(f"  {k}：{v}")


if __name__ == "__main__":
    main()
