"""B 組員資料品質稽核：不變動 A 的匯入程式及原始爬蟲輸出。
從專案根目錄執行：python -m final.member_B.audit
可選：python -m final.member_B.audit --apply-approved
"""
from __future__ import annotations
import argparse
import csv
import json
import re
import shutil
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

CATS = {'自然景觀','生態保育','歷史文化','宗教信仰','觀光景點','地方產業'}
# 這些是「審核候選」，不是已人工核准；不擅自修改原始資料。
SUGGESTIONS = {
 'page_002': ('觀光景點','觀音區旅遊總覽；原網站名稱標題過於籠統'),
 'page_006': ('地方產業','來源為觀音產業園區服務中心，產業為主要內容'),
 'page_008': ('宗教信仰','甘泉寺官方資訊，但正文過短；須複核'),
 'page_009': ('', '原文提及龍潭／楊梅交界；與觀音區甘泉寺可能混淆，先核實地點，勿直接採用'),
 'page_015': ('', '觀音坑溪位於新北五股及淡水河流域，不是桃園觀音區；先檢查收錄目的'),
 'page_028': ('歷史文化', '石門水庫移民聚落─觀音草漯移民新村，需確認正式標題'),
 'extra_003': ('','網站導覽頁非單一地方專題，建議維持未分類'),
 'extra_004': ('','原抓取不可用，保留未分類'),
 'extra_005': ('','全桃園景點目錄，不等於觀音專屬內容'),
 'extra_041': ('生態保育','觀新藻礁相關影片；先確認字幕與原始影片內容'),
 'extra_043': ('觀光景點','蓮花季影片；與 extra_044 比對主題一致性'),
 'extra_044': ('觀光景點','蓮花季影片；與 extra_043 比對主題一致性'),
}
TITLE_CANDIDATES = {'page_002':'觀音區｜桃園觀光導覽網','page_028':'石門水庫移民聚落─觀音草漯移民新村',
 'page_018':'草漯沙丘地質公園','page_019':'觀新藻礁生態系野生動物保護區',
 'extra_016':'白沙岬燈塔','extra_018':'甘泉寺','extra_020':'蓮荷園休閒農場'}
NOISE = [
 ('javascript','(?:adsbygoogle|\\$\\s*\\(\\s*function|addEventListener|preventDefault|var\\s+\\$[a-zA-Z])'),
 ('site_navigation','(?:跳過此子選單列|跳到主要內容區塊|:::|上一張下一張|字級縮小|字級放大|加入收藏)'),
 ('wiki_markup','(?:維基百科，自由的百科全書|维基百科，自由的百科全书|坐标：参数：)'),
]

def rows_csv(path):
 if not path.is_file(): return [], []
 with path.open('r',encoding='utf-8-sig',newline='') as f:
  reader=csv.DictReader(f); return list(reader), list(reader.fieldnames or [])

def write_csv(path, rows, columns):
 path.parent.mkdir(parents=True,exist_ok=True)
 with path.open('w',encoding='utf-8-sig',newline='') as f:
  writer=csv.DictWriter(f,fieldnames=columns,extrasaction='ignore');writer.writeheader();writer.writerows(rows)

def load_records(root):
 path=root/'output/index.jsonl'
 if not path.is_file(): raise FileNotFoundError('找不到 output/index.jsonl；請在完整 GitHub 專案根目錄執行')
 return [json.loads(x) for x in path.read_text(encoding='utf-8-sig').splitlines() if x.strip()]

def clean_preview(content, maxchars=450):
 text=str(content or '')
 # 僅用於報告預覽；嚴禁直接套用到正式正文造成資料消失
 lines=[]
 for line in text.splitlines():
  s=line.strip()
  if not s:continue
  if re.search(r'adsbygoogle|preventDefault|addEventListener',s,re.I) and len(s)<250:continue
  s=re.sub(r'^(:{3,}|跳到主要內容區塊)+','',s).strip()
  if s:lines.append(s)
 return '\n'.join(lines)[:maxchars]

def timestamp_problem(segment):
 try:
  a=float(segment.get('start_seconds'));b=float(segment.get('end_seconds'))
  return a<0 or b<=a
 except (ValueError,TypeError):return True

def audit(root):
 records=load_records(root); directory=root/'final/member_B/output';directory.mkdir(parents=True,exist_ok=True)
 existing,headers=rows_csv(root/'data/category_review.csv')
 review_by_id={r.get('doc_id'):r for r in existing}
 issues=[];review=[];comparisons=[];counts=Counter();ids=Counter(x.get('id') for x in records)
 for rec in records:
  rid=rec.get('id','');kind=rec.get('type','');title=rec.get('title') or '';content=rec.get('content') or ''
  raw_cat=(rec.get('topics') or {}).get('primary') or '';entry=review_by_id.get(rid,{})
  current=entry.get('最終分類（人工填）',raw_cat)
  suggested,reason=SUGGESTIONS.get(rid,('',''))
  if ids[rid]>1:issues.append([rid,'error','duplicate_id',f'同 ID {ids[rid]} 筆','需確認唯一 ID'])
  if not rec.get('source_url'):issues.append([rid,'error','missing_source','缺少原始網址','不能直接匯入'])
  if not rec.get('crawled_at'):issues.append([rid,'error','missing_timestamp','缺少取得時間','需補正原始紀錄'])
  if not title:issues.append([rid,'review','missing_title','缺少標題','核對原始網站後人工填寫；勿虛構'])
  if not content:issues.append([rid,'review','missing_content','正文／字幕為空','記錄狀態並保留空值'])
  if kind=='web':
   for code,pattern in NOISE:
    hits=list(re.finditer(pattern,content,re.I))
    if hits:issues.append([rid,'review',code,f'{len(hits)} 處，例如：{content[max(0,hits[0].start()-35):hits[0].end()+65][:130]}','人工比較後再修改正文'])
  if current and current not in CATS:issues.append([rid,'error','invalid_category',current,'只可使用六個子類'])
  if not current:issues.append([rid,'review','unclassified','目前未分類','確認是否為目錄、無效來源或待分類內容'])
  if rid in SUGGESTIONS:issues.append([rid,'review','classification_review',reason,'需人工核對，候選不等於核准'])
  if len(content)>0 and rid in set(TITLE_CANDIDATES)|{'page_005','page_006','page_007','page_015','extra_014'}:
   comparisons.append({'doc_id':rid,'原標題':title,'標題候選（待核對）':TITLE_CANDIDATES.get(rid,''),'原始內容片段':re.sub(r'\s+',' ',content)[:450],'僅供比對之去雜訊預覽':clean_preview(content).replace('\n',' ')[:450],'來源網址':rec.get('source_url',''),'注意':'僅供人工比對；未改動原文'})
  for image in rec.get('images') or []:
   if image.get('kind')=='video_frame':counts['frames_in_index']+=1
   else:counts['images_in_index']+=1
   fn=Path(image.get('file') or image.get('file_path') or '').name
   if fn and not (root/'output/images'/fn).is_file():
    issues.append([rid,'review','missing_image_file',fn,'核對來源檔案，勿補假圖'])
  review.append({'doc_id':rid,'類型':'影片' if kind=='video' else '網頁','標題':title,'程式分類':raw_cat,'A目前最終分類':current,'建議分類（非核准）':suggested,'審核原因／疑點':reason,'人工核准':'','核准後最終分類':'','人工備註':'','來源網址':rec.get('source_url','')})
  counts[f'doc_{kind}']+=1
 video_dir=root/'output/video_multimodal';seen_vid=set()
 for file in sorted(video_dir.glob('*.json')) if video_dir.is_dir() else []:
  if file.stem=='summary':continue
  try:v=json.loads(file.read_text(encoding='utf-8-sig'))
  except (OSError,ValueError):issues.append([file.stem,'error','bad_video_json','無法解析多軌 JSON','修正來源檔']);continue
  vid=v.get('id',file.stem);seen_vid.add(vid);segments=v.get('subtitle_segments') or []
  counts['subtitle_segments_input']+=len(segments)
  if not segments:issues.append([vid,'review','no_subtitles','沒有多軌字幕','保留未取得狀態'])
  bad=sum(timestamp_problem(s) for s in segments)
  if bad:issues.append([vid,'error','invalid_subtitle_time',str(bad)+' 段時間不合法','核對時間戳並修正'])
  if any('師妹水庫' in (s.get('text') or '') for s in segments):
   issues.append([vid,'review','asr_typo','找到「師妹水庫」等疑似語音誤辨','須聽原音核對「石門水庫」'])
 counts['documents']=len(records);counts['review_rows']=len(review);counts['video_json']=len(seen_vid)
 write_csv(directory/'cleaning_audit.csv',[dict(zip(['doc_id','severity','issue_type','evidence','action'],i)) for i in issues],['doc_id','severity','issue_type','evidence','action'])
 write_csv(directory/'category_review_proposals.csv',review,['doc_id','類型','標題','程式分類','A目前最終分類','建議分類（非核准）','審核原因／疑點','人工核准','核准後最終分類','人工備註','來源網址'])
 write_csv(directory/'cleaning_comparison.csv',comparisons,['doc_id','原標題','標題候選（待核對）','原始內容片段','僅供比對之去雜訊預覽','來源網址','注意'])
 summary={'source':'output/index.jsonl 與 output/video_multimodal/*.json（GitHub 本機版本）','counts':dict(counts),'issue_counts':dict(Counter(i[2] for i in issues)),'readme':'審核候選不得視為人工已確認'}
 (directory/'quality_summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
 return summary

def apply_approved(root):
 proposals,_=rows_csv(root/'final/member_B/output/category_review_proposals.csv')
 original,fields=rows_csv(root/'data/category_review.csv')
 if not original or not fields:raise ValueError('找不到 A 的分類表')
 # 禁止其他欄位被修改；A 的 import_data.py 使用第 9 欄下標 8
 if fields[8]!='最終分類（人工填）':raise ValueError('A 的分類 CSV 第 9 欄位置已變更，停止套用')
 updates={}
 for p in proposals:
  if p.get('人工核准','').strip()!='是':continue
  category=p.get('核准後最終分類','').strip()
  if category not in CATS and category!='':raise ValueError(f"{p['doc_id']} 的分類不合法：{category}")
  if not p.get('人工備註','').strip():raise ValueError(f"{p['doc_id']} 缺少人工備註")
  updates[p['doc_id']]=(category,p['人工備註'].strip())
 if not updates:print('尚無「人工核准=是」的資料，不修改 A 的分類表');return 0
 known={r['doc_id'] for r in original}
 if not set(updates)<=known:raise ValueError('審核表含有未知 doc_id')
 stamp=datetime.now().strftime('%Y%m%d_%H%M%S');target=root/'data/category_review.csv'
 shutil.copy2(target,target.with_name(f'category_review.backup_{stamp}.csv'))
 for r in original:
  if r['doc_id'] in updates:
   r[fields[8]],r[fields[9]]=updates[r['doc_id']]
 write_csv(target,original,fields)
 print(f'套用 {len(updates)} 筆已明確人工核准的分類（原檔已備份）')
 return len(updates)

def main(argv=None):
 p=argparse.ArgumentParser();p.add_argument('--root',default='.');p.add_argument('--apply-approved',action='store_true')
 a=p.parse_args(argv);root=Path(a.root).resolve()
 if a.apply_approved:apply_approved(root)
 else:
  s=audit(root);print('B 資料品質稽核完成：',s['counts']);print('問題類型：',s['issue_counts']);print('輸出：final/member_B/output/')
if __name__=='__main__':main()
