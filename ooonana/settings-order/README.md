# Ooonana Kindle PW4 — Settings-first layout

This changes the Blocks **My Kindle** and settings subpages on the exact Preview 6 launcher. My Kindle starts with its most useful settings categories, then existing quick actions, Basic/Advanced and Compact preferences, and device/reading information. Everything remains in the same native pager. Settings-only section labels are light, left-aligned, and rounded which exposes groups more clearly without changing any native control. Network and transfer keeps its independent wireless, transfer, diagnostics and storage groups.

The native settings views/callbacks are preserved; there are no new settings keys, option checks, radio behavior, permissions, or service changes. The original eight content sections are moved as whole views before the pager is built. If those sections don't match, the reorder is skipped rather than guessing. Control layouts and conditional visibility are otherwise native. Classic mode is untouched.

From the directory containing this folder, compile with `bash ooonana-settings7/compile.sh` (override `SDK`, `JAVAC`, `SMALI_JARS` as needed). Run `python ooonana-settings7/patch.py MERGED_SMALI ooonana-settings7/build/helpers` against the Preview 6 launcher disassembly, then assemble with API 25. Do not ship the compile-only stub. For a source-only repo use the same scripts with your API25 SDK and smali setup.

Tests: Java permutation test checks all eight original views remain represented and settings come first. Both patch hooks assert exact code structure and reject any changed native instance calls. Exact Preview 6 launcher plus patch assembled and passed DEX inspection. No physical PW4 rendering or touch test was run.
