import csv
import json
import tempfile
import unittest
from pathlib import Path
from final.member_B.audit import audit, apply_approved, timestamp_problem

class MemberBAuditTests(unittest.TestCase):
 def test_timestamps(self):
  self.assertTrue(timestamp_problem({'start_seconds':2,'end_seconds':1}))
  self.assertTrue(timestamp_problem({'start_seconds':0,'end_seconds':0}))
  self.assertFalse(timestamp_problem({'start_seconds':1.5,'end_seconds':3.5}))
 def test_audit_and_approval(self):
  with tempfile.TemporaryDirectory() as td:
   root=Path(td);(root/'output').mkdir();(root/'data').mkdir()
   d={'id':'page_006','type':'web','title':'觀音產業園區','source_url':'https://example.org','crawled_at':'2026-10-01T08:00:00+08:00','content':'這裡介紹工業區與產業。','topics':{'primary':'自然景觀'},'images':[]}
   (root/'output/index.jsonl').write_text(json.dumps(d,ensure_ascii=False)+'\n',encoding='utf-8')
   with (root/'data/category_review.csv').open('w',encoding='utf-8-sig',newline='') as f:
    w=csv.writer(f);w.writerow(['doc_id','類型','標題','網址','內容前 150 字','程式分類','程式分數','程式依據關鍵字','最終分類（人工填）','修改原因（人工填）']);w.writerow(['page_006','網頁','觀音產業園區','https://example.org','','自然景觀','','','自然景觀',''])
   s=audit(root);self.assertEqual(s['counts']['documents'],1)
   p=root/'final/member_B/output/category_review_proposals.csv'
   with p.open(encoding='utf-8-sig',newline='') as f:rows=list(csv.DictReader(f))
   self.assertEqual(rows[0]['建議分類（非核准）'],'地方產業')
   self.assertEqual(apply_approved(root),0)
   rows[0].update({'人工核准':'是','核准後最終分類':'地方產業','人工備註':'已核對為產業園區'})
   with p.open('w',encoding='utf-8-sig',newline='') as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
   self.assertEqual(apply_approved(root),1)
   with (root/'data/category_review.csv').open(encoding='utf-8-sig') as f:self.assertIn('地方產業',f.read())
if __name__=='__main__':unittest.main()
