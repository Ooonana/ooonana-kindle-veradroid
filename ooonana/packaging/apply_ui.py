#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
from pathlib import Path
import argparse, re, shutil

def method(text, sig, fn):
    pattern = rf'(?m)^\.method {re.escape(sig)}\n[\s\S]+?^\.end method'
    text,n=re.subn(pattern,lambda m:fn(m[0]),text)
    assert n==1,sig
    return text

def once(s,old,new):
    assert s.count(old)==1,old
    return s.replace(old,new,1)

def merge(root, helpers):
    dest=root/'com/veradroid/home'
    f=dest/'BlocksHome.smali'
    text=f.read_text()
    for sig,name,typ in [('appCols','columns','I'),('appCellH','cellHeight','I')]:
        text=method(text,'private '+sig+'()I',lambda s:f'''.method private {sig}()I
    .registers 2

    iget-object v0, p0, Lcom/veradroid/home/BlocksHome;->a:Lcom/veradroid/home/HomeActivity;
    invoke-static {{v0}}, Lcom/veradroid/home/OoonanaGrid;->{name}(Landroid/content/Context;){typ}
    move-result v0
    return v0
.end method''')
    def search(s):
        return once(s,'    .line 1062\n','''    invoke-static {v2, p0}, Lcom/veradroid/home/OoonanaGrid;->addSearch(Landroid/widget/LinearLayout;Lcom/veradroid/home/BlocksHome;)V

    .line 1062
''')
    text=method(text,'private buildApps()Landroid/view/View;',search)
    text=method(text,'private appTile(Landroid/content/pm/ResolveInfo;)Landroid/view/View;',lambda s:once(s,'    return-object v0','''    invoke-static {v0}, Lcom/veradroid/home/OoonanaGrid;->style(Landroid/widget/LinearLayout;)V
    return-object v0'''))
    def grid(s):
        s=once(s,'    move-result-object v2\n\n    .line 1098','''    move-result-object v2
    move-object/from16 v0, p0
    iget-object v14, v0, Lcom/veradroid/home/BlocksHome;->a:Lcom/veradroid/home/HomeActivity;
    iget-object v15, v0, Lcom/veradroid/home/BlocksHome;->appGrid:Landroid/widget/LinearLayout;
    invoke-static {v2, v0, v14, v15}, Lcom/veradroid/home/OoonanaGrid;->items(Ljava/util/List;Lcom/veradroid/home/BlocksHome;Lcom/veradroid/home/HomeActivity;Landroid/widget/LinearLayout;)Ljava/util/List;
    move-result-object v2

    .line 1098''')
        s=once(s,'    add-int/lit8 v13, v14, 0x1','    move v13, v14')
        s=once(s,'    if-nez v6, :cond_b9','    goto :cond_b9')
        return once(s,'    add-int/lit8 v14, v6, -0x1','    move v14, v6')
    text=method(text,'private renderApps()V',grid)
    text+='''
.method renderOoonanaApps()V
    .registers 2

    const/4 v0, 0x0
    iput v0, p0, Lcom/veradroid/home/BlocksHome;->appPage:I
    invoke-direct {p0}, Lcom/veradroid/home/BlocksHome;->renderApps()V
    return-void
.end method
'''
    f.write_text(text)
    p=dest/'BlocksPanel.smali'
    s=p.read_text()
    start=s.index('    .line 330\n')
    end=s.index('    .line 331\n',start)
    old=s[start:end]
    assert old.count('BlocksPanel;->refreshBox:')==1 and old.count('LinearLayout;->addView(')==1
    new='''    .line 330
    move-object/from16 v0, p0
    iget-object v0, v0, Lcom/veradroid/home/BlocksPanel;->refreshBox:Landroid/widget/LinearLayout;
    move-object/from16 v1, v33
    invoke-static {v0, v1}, Lcom/veradroid/home/OoonanaQuickPanel;->install(Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;)V

'''
    p.write_text(s[:start]+new+s[end:])
    hs=sorted((helpers/'com/veradroid/home').glob('Ooonana*.smali'))
    assert len(hs)>=3,hs
    for h in hs:
        assert not (dest/h.name).exists(),h
        shutil.copy2(h,dest/h.name)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('base',type=Path)
    parser.add_argument('helpers',type=Path)
    a=parser.parse_args()
    merge(a.base,a.helpers)
    print('App drawer and screen modes UI hooks installed')
