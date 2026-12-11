#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply Settings-only view layout changes to the exact Preview 6 launcher."""
from pathlib import Path
import re, shutil, sys

D = 'Lcom/veradroid/home/OoonanaSettingsLayout;'

def method(text, signature, fn):
    pat = rf'(?ms)^\.method {re.escape(signature)}\n.*?^\.end method$'
    out, n = re.subn(pat, lambda m:fn(m[0]), text)
    assert n == 1, signature
    return out

def once(text, x, y):
    assert text.count(x) == 1, (x, text.count(x))
    return text.replace(x, y, 1)

def overview(s):
    for code, name in [(10,'content'),(32,'sh'),(22,'list'),(13,'devBox'),(25,'modeBox'),(34,'simpleBox')]:
        assert re.search(rf'\.local v{code}, "{name}":Landroid/widget/LinearLayout;',s), (code,name)
    anchor = '    .line 1371\n    move-object/from16 v0, p0\n\n    invoke-virtual {v0, v10}, Lcom/veradroid/home/BlocksHome;->paged(Landroid/widget/LinearLayout;)Landroid/view/View;'
    return once(s, anchor, f'''    move-object/from16 v0, v10
    move-object/from16 v1, v32
    move-object/from16 v2, v22
    move-object/from16 v3, v13
    move-object/from16 v4, v25
    move-object/from16 v5, v34
    invoke-static/range {{v0 .. v5}}, {D}->overview(Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;Landroid/widget/LinearLayout;)V

''' + anchor)

def header(s):
    anchor='    move-result-object v3\n\n    invoke-virtual {v0, v3}, Landroid/widget/LinearLayout;->addView(Landroid/view/View;)V'
    return once(s,anchor, f'    move-result-object v3\n\n    invoke-static {{v3}}, {D}->sectionHeader(Landroid/view/View;)V\n\n    invoke-virtual {{v0, v3}}, Landroid/widget/LinearLayout;->addView(Landroid/view/View;)V')

def verify_handlers(before, after):
    unchanged = lambda s: [x.strip() for x in s.splitlines() if x.strip().startswith(('invoke-virtual','invoke-direct','invoke-interface'))]
    assert unchanged(before) == unchanged(after), 'unexpected change to native methods'

if __name__=='__main__':
    root, helpers = (Path(a)/'com/veradroid/home' for a in sys.argv[1:])
    edits = {
        'BlocksHome.smali': ('private buildMe()Landroid/view/View;', overview),
        'BlocksSettings.smali': ('private group(Landroid/widget/LinearLayout;Lcom/veradroid/home/Icons$Kind;Ljava/lang/String;)Landroid/widget/LinearLayout;', header)
    }
    for name,(signature,fn) in edits.items():
        path=root/name
        before=path.read_text()
        after=method(before,signature,fn)
        verify_handlers(before,after)
        path.write_text(after)
    found=sorted(helpers.glob('OoonanaSettings*.smali'))
    assert {x.name for x in found}=={'OoonanaSettingsLayout.smali','OoonanaSettingsOrder.smali'}
    for f in found:
        assert not (root/f.name).exists(),f
        shutil.copyfile(f,root/f.name)
    print('Settings layout integrated; verified native action calls are unchanged.')
