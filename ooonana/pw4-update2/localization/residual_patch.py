from pathlib import Path
import json,re
p=Path('home/smali/com/veradroid/home/BlocksFiles.smali')
s=p.read_text(encoding='utf8')
rules=[
 ('render()V','/\u4e66\u5e93/\u6700\u8fd1','/Library/Recent',1),
 ('render()V','/\u56fe\u7247','/Pictures',1),
 ('render()V','/\u7b14\u8bb0/\u4e66\u7b7e','/Notes and bookmarks',1),
 ('render()V',' Item',' results',1),
 ('render()V','Search:','Search: ',1),
 ('shortPath(Ljava/lang/String;)Ljava/lang/String;','/Kindle \u4e66\u5e93','/Kindle Library',2),
 ('searchDialog()V','Only in the current column (','Search is limited to the current tab (',1),
 ('searchDialog()V',') Lee, look.',').',1),
]
for method,old,new,wanted in rules:
 needle=re.compile(r'(^\.method [^\n]*'+re.escape(method)+r'\n)(.*?)(^\.end method)',re.M|re.S)
 blob=needle.search(s)
 assert blob, method
 before=json.dumps(old,ensure_ascii=True)
 after=json.dumps(new,ensure_ascii=True)
 count=blob[2].count(before)
 assert count==wanted,(method,old,count,wanted)
 s=s[:blob.start(2)]+blob[2].replace(before,after)+s[blob.end(2):]
p.write_bytes(s.encode('utf8'))
print(sum(r[3] for r in rules),'changes')
