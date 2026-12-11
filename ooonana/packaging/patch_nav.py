#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply the single helper hook to an exact, disassembled VeraHome NavBarService."""
from pathlib import Path
import argparse
parser = argparse.ArgumentParser()
parser.add_argument("smali_root", type=Path)
args = parser.parse_args()
nav = args.smali_root / "com/veradroid/home/NavBarService.smali"
s = nav.read_text()
header = ".method private build(I)Landroid/view/View;\n"
assert s.count(header) == 1
p = s.index(header)
q = s.index(".end method", p)
whole = s[p:q]
before = "    return-object v1\n"
assert whole.count(before) == 1 and "wrap\":Landroid/widget/LinearLayout;" in whole
assert "->decorate(" not in whole
hook = ("    invoke-static {v1}, Lcom/veradroid/home/OoonanaNav;->decorate"
        "(Landroid/widget/LinearLayout;)V\n\n")
nav.write_text(s[:p] + whole.replace(before, hook + before, 1) + s[q:])
