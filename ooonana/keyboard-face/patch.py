#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Replace presentation hooks only in the pinned PW4 VeraIME DEX."""
from pathlib import Path
import re, shutil, sys, zipfile

def once(text,old,new):
    assert text.count(old)==1,(old,text.count(old))
    return text.replace(old,new,1)

def method(text,sig,change):
    pattern=rf'(?ms)^\.method {re.escape(sig)}\n.*?^\.end method$'
    out,n=re.subn(pattern,lambda x:change(x[0]),text)
    assert n==1,sig
    return out

def patch(root,helpers):
    d=root/'com/veradroid/ime'
    f=d/'VeraImeService.smali'
    text=f.read_text()
    def key(s):
        return once(s, '    invoke-direct {p0, p1, v2, v6}, Lcom/veradroid/ime/VeraImeService;->text(Ljava/lang/String;FZ)Landroid/widget/TextView;',
           '    invoke-static {p0, p1, v2}, Lcom/veradroid/ime/OoonanaKeyFace;->create(Landroid/inputmethodservice/InputMethodService;Ljava/lang/String;F)Landroid/widget/TextView;')
    text=method(text,'private key(Ljava/lang/String;FLandroid/view/View$OnClickListener;)Landroid/widget/TextView;',key)
    def background(s):
        s=once(s,'const/high16 v7, 0x40000000    # 2.0f','const/high16 v7, 0x3f800000    # 1.0f')
        return once(s,'const/4 v6, 0x0','const/high16 v6, 0x40800000    # 4.0f\n\n    invoke-direct {p0, v6}, Lcom/veradroid/ime/VeraImeService;->dp(F)I\n\n    move-result v6\n\n    int-to-float v6, v6')
    text=method(text,'private keyBackground()Landroid/graphics/drawable/StateListDrawable;',background)
    def row(s):
        s=once(s,'const/high16 v1, 0x40400000    # 3.0f','const/high16 v1, 0x40000000    # 2.0f')
        assert s.count('const/high16 v2, 0x40000000    # 2.0f') == 1
        return s
    text=method(text,'private row()Landroid/widget/LinearLayout;',row)
    def letters(s):
        return once(s,'    .line 871\n    iget-object v7,',
          '    .line 871\n    invoke-static {v6}, Lcom/veradroid/ime/OoonanaKeyFace;->finishLetterRow(Landroid/widget/LinearLayout;)V\n\n    iget-object v7,')
    text=method(text,'private buildKeyboard()V',letters)
    assert text.count('"Arguments"')==2
    text=text.replace('"Arguments"','"Symbols"')
    text=once(text,'"space"','"Space"')
    f.write_text(text)
    # Replace the candidate view, but preserve its existing callback interfaces.
    candidate=helpers/'com/veradroid/ime/CandidateBar.smali'
    assert candidate.is_file()
    shutil.copyfile(candidate,d/'CandidateBar.smali')
    found=sorted((helpers/'com/veradroid/ime').glob('OoonanaKey*.smali'))
    assert {x.name for x in found}=={'OoonanaKeyFace.smali','OoonanaKeyMetrics.smali','OoonanaKeyFace$$ExternalSyntheticLambda0.smali'}
    for x in found:
        assert not (d/x.name).exists()
        shutil.copyfile(x,d/x.name)

def apk(old,dex,out):
    with zipfile.ZipFile(old) as a,zipfile.ZipFile(out,'w') as b:
        for e in a.infolist():
            if not e.filename.startswith('META-INF/'):
                b.writestr(e,dex.read_bytes() if e.filename=='classes.dex' else a.read(e))
if __name__=='__main__':
    mode=sys.argv[1]
    (patch if mode=='smali' else apk)(*(Path(p) for p in sys.argv[2:]))
