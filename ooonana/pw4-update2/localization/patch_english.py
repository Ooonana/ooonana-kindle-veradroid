#!/usr/bin/env python3
"""Replace exact class-scoped UI const-string literals, no bytecode edits."""
from pathlib import Path
import fnmatch,json,re,sys,collections
root=Path(__file__).resolve().parent
src=Path(sys.argv[1]) if len(sys.argv)>1 else root
matcher=re.compile(r'^([ \t]*const-string(?:/jumbo)?[ \t]+[vp]\d+,\s+)(".*")([ \t]*)$',re.M)
mapping=[]
for line in (root/'english-reviewed.txt').read_text(encoding='utf-8-sig').splitlines():
 if not line or line.startswith('#'):continue
 cls,old,new=line.split('|',2)
 if old==new:continue
 if '\\' in old:
  try:old=json.loads('"'+old+'"')
  except ValueError:pass
 assert cls and old and new
 mapping.append((cls,old,new))
counts=collections.Counter(); totals=collections.Counter(); byclass=collections.Counter()
for app in ('home','ime'):
 for p in sorted((src/app/'smali/com/veradroid').rglob('*.smali')):
  s=p.read_text(encoding='utf8')
  pairs={o:(i,n) for i,(c,o,n) in enumerate(mapping) if fnmatch.fnmatchcase(p.stem,c)}
  if not pairs:continue
  def change(m):
   try:old=json.loads(m[2])
   except ValueError:return m[0]
   if old not in pairs:return m[0]
   i,new=pairs[old]
   ph=r'%((?:\d+\$)?[-+#0 ]*\d*(?:\.\d+)?[a-zA-Z%])'
   assert re.findall(ph,old)==re.findall(ph,new),(p,old,new)
   counts[i]+=1;totals[app]+=1;byclass[app,p.stem]+=1
   return m[1]+json.dumps(new,ensure_ascii=True)+m[3]
  out=matcher.sub(change,s)
  if out!=s:p.write_bytes(out.encode('utf8'))
audit={'replacements':dict(totals),'matched_rules':len(counts),'unmatched_rules':[{'class':c,'original':o} for i,(c,o,n) in enumerate(mapping) if i not in counts],
       'classes':{app+'/'+cls:n for (app,cls),n in byclass.items()}}
(root/'audit-result.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf8')
print(json.dumps(audit,ensure_ascii=True))
