#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply the ink surface styling to verified Preview 5 launcher smali."""
from pathlib import Path
import re, shutil, sys, zipfile
D='Lcom/veradroid/home/OoonanaInkTheme;'
def once(s,a,b):
    assert s.count(a)==1,(a,s.count(a))
    return s.replace(a,b,1)
def method(s,key,fn):
    pat=rf'(?ms)^\.method {re.escape(key)}\n.*?^\.end method$'
    s,n=re.subn(pat,lambda m:fn(m[0]),s)
    assert n==1,key
    return s
def patch(root,helpers):
    d=root/'com/veradroid/home'
    f=d/'Blocks$Frame.smali'
    s=method(f.read_text(),'public draw(Landroid/graphics/Canvas;)V',lambda old:f'''.method public draw(Landroid/graphics/Canvas;)V
    .registers 15
    move-object v0, p1
    iget-object v1, p0, Lcom/veradroid/home/Blocks$Frame;->p:Landroid/graphics/Paint;
    invoke-virtual {{p0}}, Lcom/veradroid/home/Blocks$Frame;->getBounds()Landroid/graphics/Rect;
    move-result-object v10
    iget v2, v10, Landroid/graphics/Rect;->left:I
    iget v3, v10, Landroid/graphics/Rect;->top:I
    iget v4, v10, Landroid/graphics/Rect;->right:I
    iget v5, v10, Landroid/graphics/Rect;->bottom:I
    iget v6, p0, Lcom/veradroid/home/Blocks$Frame;->st:I
    iget v7, p0, Lcom/veradroid/home/Blocks$Frame;->sh:I
    iget v8, p0, Lcom/veradroid/home/Blocks$Frame;->inner:I
    iget-boolean v9, p0, Lcom/veradroid/home/Blocks$Frame;->filled:Z
    sub-int/2addr v4, v7
    sub-int/2addr v5, v7
    invoke-static/range {{v0 .. v9}}, {D}->drawFrame(Landroid/graphics/Canvas;Landroid/graphics/Paint;IIIIIIIZ)V
    return-void
.end method''')
    s=method(s,'drawCut(Landroid/graphics/Canvas;IIIZ)V',lambda old:f'''.method drawCut(Landroid/graphics/Canvas;IIIZ)V
    .registers 14
    iget-boolean v7, p0, Lcom/veradroid/home/Blocks$Frame;->filled:Z
    if-nez v7, :done
    move-object v0, p1
    iget-object v1, p0, Lcom/veradroid/home/Blocks$Frame;->p:Landroid/graphics/Paint;
    move v2, p2
    iget v7, p0, Lcom/veradroid/home/Blocks$Frame;->sh:I
    sub-int v3, p3, v7
    move v4, p4
    iget v5, p0, Lcom/veradroid/home/Blocks$Frame;->st:I
    move v6, p5
    invoke-static/range {{v0 .. v6}}, {D}->drawCut(Landroid/graphics/Canvas;Landroid/graphics/Paint;IIIIZ)V
    :done
    return-void
.end method''')
    f.write_text(s)
    f=d/'Blocks.smali';s=f.read_text()
    s=method(s,'static box(Landroid/content/Context;IZ)Landroid/graphics/drawable/GradientDrawable;',lambda v:once(v,
       '    return-object v0',f'    invoke-static {{v0, p0, p1, p2}}, {D}->softenBox(Landroid/graphics/drawable/GradientDrawable;Landroid/content/Context;IZ)V\n\n    return-object v0'))
    for key,reg,view in [('static header(Landroid/content/Context;Ljava/lang/String;)Landroid/widget/TextView;','v1','TextView'),
       ('static header(Landroid/content/Context;Lcom/veradroid/home/Icons$Kind;Ljava/lang/String;)Landroid/view/View;','v4','LinearLayout')]:
        s=method(s,key,lambda v:once(v,f'    invoke-virtual {{v0, {reg}}}, Landroid/widget/{view};->setBackgroundColor(I)V',
                                      f'    invoke-static {{v0, {reg}}}, {D}->header(Landroid/view/View;I)V'))
    def head(v):
        v=once(v,'const/4 v5, 0x6','const/16 v5, 0x9')
        return once(v,'const/high16 v2, 0x41d00000    # 26.0f','const/high16 v2, 0x41e00000    # 28.0f')
    s=method(s,'static pageHead(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;Landroid/view/View;)Landroid/widget/LinearLayout;',head)
    f.write_text(s)
    f=d/'BlocksHome.smali'; s=f.read_text()
    s=method(s,'private buildHome()Landroid/view/View;',lambda v:once(v,'"Home"','"Library"'))
    s=method(s,'private continueCard()Landroid/view/View;',lambda v:once(v,'->frameDouble(Landroid/content/Context;)','->frame(Landroid/content/Context;)'))
    f.write_text(s)
    f=d/'OoonanaGrid.smali';s=f.read_text()
    s=method(s,'static style(Landroid/widget/LinearLayout;Landroid/widget/TextView;)V',lambda v:once(v,
       '    invoke-virtual {v3, v4}, Landroid/view/View;->setLayoutParams(Landroid/view/ViewGroup$LayoutParams;)V',
       f'    invoke-virtual {{v3, v4}}, Landroid/view/View;->setLayoutParams(Landroid/view/ViewGroup$LayoutParams;)V\n\n    invoke-static {{v3}}, {D}->appIcon(Landroid/view/View;)V'))
    f.write_text(s)
    f=d/'OoonanaNav.smali';s=f.read_text()
    s=method(s,'static decorate(Landroid/widget/LinearLayout;)V',lambda v:once(v,
       '    invoke-virtual {v2, v3}, Landroid/widget/LinearLayout;->setBackgroundColor(I)V',
       f'    invoke-static {{v2, v3}}, {D}->navBase(Landroid/widget/LinearLayout;I)V'))
    f.write_text(s)
    f=d/'OoonanaQuickPanel.smali';s=f.read_text()
    s=method(s,'static install(Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;)V',lambda v:once(v,
       '    invoke-virtual {v14, v9}, Landroid/widget/TextView;->setText(Ljava/lang/CharSequence;)V',
       f'    invoke-virtual {{v14, v9}}, Landroid/widget/TextView;->setText(Ljava/lang/CharSequence;)V\n\n    invoke-static {{v14}}, {D}->quickMode(Landroid/widget/TextView;)V'))
    f.write_text(s)
    f=d/'OoonanaRecentsCarousel.smali';s=f.read_text()
    s=method(s,'private cardify(Landroid/widget/LinearLayout;)V',lambda v:once(v,
       '    invoke-virtual {p1, v1}, Landroid/widget/LinearLayout;->setBackground(Landroid/graphics/drawable/Drawable;)V',
       f'    invoke-static {{p1}}, {D}->recentCard(Landroid/widget/LinearLayout;)V'))
    f.write_text(s)
    f=d/'BlocksPanel.smali';s=f.read_text()
    for a,b in [('Quick settings','Quick controls'),('Screen light','Front light'),('Refresh mode','Screen mode')]:
        s=once(s,'"'+a+'"','"'+b+'"')
    f.write_text(s)
    found=sorted((helpers/'com/veradroid/home').glob('OoonanaInk*.smali'))
    assert len(found)==4
    for x in found:
        assert not (d/x.name).exists()
        shutil.copyfile(x,d/x.name)
if __name__=='__main__':
    mode,*p=sys.argv[1:]
    if mode=='smali': patch(*(Path(x) for x in p))
    else:
        with zipfile.ZipFile(p[0]) as a,zipfile.ZipFile(p[2],'w') as b:
            for m in a.infolist():
                if not m.filename.startswith('META-INF/'):
                    b.writestr(m,Path(p[1]).read_bytes() if m.filename=='classes.dex' else a.read(m))
