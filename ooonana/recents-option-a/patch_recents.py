#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Swap only the optional Recents helpers and screen title on Preview 6."""
import re, shutil, sys
from pathlib import Path
root,helper=(Path(x)/'com/veradroid/home' for x in sys.argv[1:3])
old={p.name for p in root.glob('OoonanaRecents*.smali')}
new={p.name:p for p in helper.glob('OoonanaRecents*.smali')}
metric=helper/'OoonanaCarouselMetrics.smali'
assert old <= new.keys() and len(old)>=4,(old,list(new))
assert not (root/metric.name).exists()
for name,p in new.items():shutil.copyfile(p,root/name)
shutil.copyfile(metric,root/metric.name)
f=root/'SwitcherActivity.smali';s=f.read_text()
sig=r'(?ms)^\.method protected onCreate\(Landroid/os/Bundle;\)V\n.*?^\.end method'
def heading(m):
    text=m[0];assert text.count('"Switch apps"')==3
    text=text.replace('"Switch apps"','"Recent apps"')
    def once(a,b):
        nonlocal text
        assert text.count(a)==1,a
        text=text.replace(a,b,1)
    once('    invoke-static {v5}, Lcom/veradroid/home/OoonanaRecentsCarousel;->attach(Landroid/widget/LinearLayout;)V',
         '    iget-boolean v6, p0, Lcom/veradroid/home/SwitcherActivity;->blk:Z\n\n'
         '    invoke-static {v5, v6}, Lcom/veradroid/home/OoonanaRecentsCarousel;->attach(Landroid/widget/LinearLayout;Z)V')
    once('    invoke-static {p0, v2}, Lcom/veradroid/home/Blocks;->sheet(Landroid/app/Activity;Landroid/widget/LinearLayout;)Landroid/view/View;\n\n'
         '    move-result-object v5\n\n'
         '    invoke-virtual {p0, v5}, Lcom/veradroid/home/SwitcherActivity;->setContentView(Landroid/view/View;)V',
         '    invoke-virtual {p0, v2}, Lcom/veradroid/home/SwitcherActivity;->setContentView(Landroid/view/View;)V')
    once('    invoke-virtual {v4, v11, v12}, Landroid/view/Window;->setLayout(II)V',
         '    iget-boolean v5, p0, Lcom/veradroid/home/SwitcherActivity;->blk:Z\n'
         '    if-eqz v5, :ooonana_launch_height_ready\n'
         '    move v12, v11\n'
         '    :ooonana_launch_height_ready\n'
         '    invoke-virtual {v4, v11, v12}, Landroid/view/Window;->setLayout(II)V')
    return text
s,n=re.subn(sig,heading,s);assert n==1
f.write_text(s)
print('Applied Option A: card with real nearby-task rails, dots, existing controls and swipe.')
