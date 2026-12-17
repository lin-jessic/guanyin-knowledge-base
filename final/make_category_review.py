"""期末作業（A）：產生人工分類審核表 data/category_review.csv

用法（在專案根目錄）：
    python -m final.make_category_review

- 讀 output/index.jsonl（期中程式的分類結果），每筆文件一列。
- 「最終分類」「修改原因」兩欄由人工填寫；import_data.py 匯入時以「最終分類」為準。
- 已存在的審核表不會被覆蓋人工填寫的內容：重跑時只補上新文件，舊列的人工欄位保留。
"""
from __future__ import annotations

import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INDEX = ROOT / "output" / "index.jsonl"
OUT = ROOT / "data" / "category_review.csv"

# 子類 → 大類（與 schema 的 categories 表一致）
CATEGORY_TREE = {
    "自然景觀": "自然環境",
    "生態保育": "自然環境",
    "歷史文化": "人文歷史",
    "宗教信仰": "人文歷史",
    "觀光景點": "產業觀光",
    "地方產業": "產業觀光",
}

FIELDS = ["doc_id", "type", "title", "source_url", "content_preview",
          "program_category", "program_scores", "program_evidence",
          "final_category", "note"]
HEADER_ZH = {
    "doc_id": "doc_id", "type": "類型", "title": "標題", "source_url": "網址",
    "content_preview": "內容前 150 字", "program_category": "程式分類",
    "program_scores": "程式分數", "program_evidence": "程式依據關鍵字",
    "final_category": "最終分類（人工填）", "note": "修改原因（人工填）",
}


def preview(text: str, n: int = 150) -> str:
    return " ".join((text or "").split())[:n]


def main() -> None:
    rows = [json.loads(line) for line in INDEX.open(encoding="utf-8") if line.strip()]

    # 保留舊審核表的人工欄位
    kept: dict[str, dict] = {}
    if OUT.exists():
        with OUT.open(encoding="utf-8-sig", newline="") as f:
            reader = csv.reader(f)
            next(reader, None)
            for r in reader:
                if r:
                    d = dict(zip(FIELDS, r))
                    kept[d["doc_id"]] = d

    out_rows = []
    for r in rows:
        t = r.get("topics") or {}
        primary = t.get("primary") or ""
        scores = t.get("scores") or {}
        evidence = (t.get("evidence") or {}).get(primary, [])
        old = kept.get(r["id"], {})
        out_rows.append({
            "doc_id": r["id"],
            "type": "影片" if r["type"] == "video" else "網頁",
            "title": r.get("title") or "",
            "source_url": r.get("source_url") or "",
            "content_preview": preview(r.get("content")),
            "program_category": primary,
            "program_scores": "、".join(f"{k}{v}" for k, v in list(scores.items())[:3]),
            "program_evidence": "、".join(evidence[:6]),
            # 預設照抄程式分類，人工不同意再改
            "final_category": old.get("final_category", primary),
            "note": old.get("note", ""),
        })

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w", encoding="utf-8-sig", newline="") as f:  # utf-8-sig：Excel 開啟不亂碼
        w = csv.writer(f)
        w.writerow([HEADER_ZH[k] for k in FIELDS])
        for row in out_rows:
            w.writerow([row[k] for k in FIELDS])

    empty = sum(1 for r in out_rows if not r["final_category"])
    print(f"已輸出 {OUT}（{len(out_rows)} 筆，其中 {empty} 筆尚無分類需人工填寫）")
    print("可用的最終分類：" + "、".join(CATEGORY_TREE) + "（或留空 = 未分類）")


if __name__ == "__main__":
    main()
