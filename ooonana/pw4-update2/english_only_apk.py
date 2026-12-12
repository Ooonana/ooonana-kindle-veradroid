from pathlib import Path
import sys, re, shutil, struct, zipfile
d=Path.cwd()
def apk(src,out,dex,english=False):
 with zipfile.ZipFile(src) as a,zipfile.ZipFile(out,'w') as b:
  for e in a.infolist():
   if e.filename.startswith('META-INF/'):continue
   data=dex if e.filename=='classes.dex' else a.read(e)
   if english and e.filename=='res/xml/method.xml':data=english_xml(data)
   b.writestr(e,data)
def english_xml(data):
 # Original AAPT XML has a first subtype (zh-CN, line 4) and a second
 # subtype (en-US, line 9). Drop just the first element, keeping string IDs.
 assert struct.unpack_from('<HHI',data)==(3,8,len(data))
 chunks=[]; p=8
 while p<len(data):
  typ,header,size=struct.unpack_from('<HHI',data,p)
  assert header>=8 and size>=header and p+size<=len(data)
  chunks.append((typ,data[p:p+size]));p+=size
 starts=[i for i,(t,c) in enumerate(chunks) if t==0x102]
 assert len(starts)==3
 a,b=starts[1:]
 assert struct.unpack_from('<I',chunks[a][1],8)[0]==4
 assert struct.unpack_from('<I',chunks[b][1],8)[0]==9
 assert chunks[a+1][0]==0x103
 assert chunks[a][1][20:24]==chunks[a+1][1][20:24]==chunks[b][1][20:24]
 body=b''.join(c for i,(t,c) in enumerate(chunks) if i not in (a,a+1))
 return struct.pack('<HHI',3,8,len(body)+8)+body
def once(s,a,b):
 assert s.count(a)==1,(a,s.count(a))
 return s.replace(a,b,1)
def method(s,prefix,fn):
 a=s.index(prefix);b=s.index('.end method',a)
 return s[:a]+fn(s[a:b])+s[b:]
def fp(x):return f'0x{struct.unpack("<I",struct.pack("<f",x))[0]:08x}'
def dim(s):
 for a,b in [
 ('const/high16 v13, 0x3f000000    # 0.5f','const v13, '+fp(.45)),
 ('const v13, 0x3ee147ae    # 0.44f','const v13, '+fp(.36)),
 ('const v13, 0x3f147ae1    # 0.58f','const v13, '+fp(.54)),
 ('const v13, 0x3f051eb8    # 0.52f','const v13, '+fp(.46)),
 ('const/16 v13, 0xb4','const/16 v13, 0xa4'),
 ('const/16 v13, 0x118','const/16 v13, 0xe0'),
 ('move-result v2\n\n    .line 196','move-result v2\n\n    const/4 v2, 0x0\n\n    .line 196'),
 ('iput-object v13, v0, Lcom/veradroid/ime/VeraImeService;->optionsKey:Landroid/widget/TextView;',
  'iput-object v13, v0, Lcom/veradroid/ime/VeraImeService;->optionsKey:Landroid/widget/TextView;\n\n    const/16 v14, 0x8\n    invoke-virtual {v13, v14}, Landroid/widget/TextView;->setVisibility(I)V'),
 ]:s=once(s,a,b)
 return s
if sys.argv[1]=='carrier':
 apk(d/'base-VeraIME.apk',d/'helpers.apk',(d/'helper-dex/classes.dex').read_bytes())
elif sys.argv[1]=='overlay':
 m=d/'ime/smali/com/veradroid/ime'
 h=d/'helpers/smali/com/veradroid/ime'
 for n in ('OoonanaKeyFace.smali','OoonanaKeyMetrics.smali'):shutil.copyfile(h/n,m/n)
 # The old generated long-click listener is no longer used and referenced a
 # helper method which has been removed.
 (m/'OoonanaKeyFace$$ExternalSyntheticLambda0.smali').unlink()
 p=m/'VeraImeService.smali';s=p.read_text(encoding='utf8')
 s=method(s,'.method public onCreateInputView()',dim)
 s=method(s,'.method private buildKeyboard()V',lambda x:once(x,'const/high16 v13, 0x3fc00000    # 1.5f','const/high16 v13, 0x3fe00000    # 1.75f'))
 s=method(s,'.method private updateCandidates()V',lambda x:once(x,'    invoke-virtual {v5, v6}, Lcom/veradroid/ime/CandidateBar;->setVisibility(I)V','    const/16 v6, 0x8\n    invoke-virtual {v5, v6}, Lcom/veradroid/ime/CandidateBar;->setVisibility(I)V'))
 s=method(s,'.method public onCreate()V',lambda x:once(x,'    invoke-direct {p0}, Lcom/veradroid/ime/VeraImeService;->openEngine()V','    nop'))
 p.write_bytes(s.encode())
elif sys.argv[1]=='pack':
 with zipfile.ZipFile(d/'ime-stage.apk') as z:
  apk(d/'base-VeraIME.apk',d/'ime-unsigned.apk',z.read('classes.dex'),True)
