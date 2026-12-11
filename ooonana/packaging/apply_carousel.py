#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply only an audited Recents UI call and new helper classes to a smali tree."""
import argparse
from pathlib import Path
import re
import shutil

p = argparse.ArgumentParser()
p.add_argument("target_tree", type=Path)
p.add_argument("helper_tree", type=Path)
a = p.parse_args()
pkg = Path("com/veradroid/home")
activity = a.target_tree / pkg / "SwitcherActivity.smali"
text = activity.read_text()
marker = "    invoke-direct {p0}, Lcom/veradroid/home/SwitcherActivity;->fill()V"
hook = (
    "    iget-object v5, p0, Lcom/veradroid/home/SwitcherActivity;->list:Landroid/widget/LinearLayout;\n\n"
    "    invoke-static {v5}, Lcom/veradroid/home/OoonanaRecentsCarousel;->attach(Landroid/widget/LinearLayout;)V\n\n"
)
match = re.search(r"(?ms)^\.method protected onCreate\(Landroid/os/Bundle;\)V\n.*?^\.end method$", text)
assert match and match.group().count(marker) == 1, "Unexpected SwitcherActivity build"
assert ".registers 16" in match.group() and "->footBox:" in match.group(), "Unexpected call site"
assert hook.strip() not in text, "Carousel already present"
helpers = sorted((a.helper_tree / pkg).glob("OoonanaRecents*.smali"))
assert len(helpers) >= 3
assert not any((a.target_tree / pkg / f.name).exists() for f in helpers)
new = text[:match.start()] + match.group().replace(marker, hook + marker, 1) + text[match.end():]
assert new.replace(hook, "", 1) == text
for helper in helpers:
    shutil.copyfile(helper, a.target_tree / pkg / helper.name)
activity.write_text(new)
print("Installed one presentation call and", len(helpers), "helper classes")
