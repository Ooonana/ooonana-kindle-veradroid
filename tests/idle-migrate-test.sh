#!/bin/sh
# fix/input-display-1126: the 11-23..11-25 setup wizard wrote IDLE_FREEZE=30 into settings.conf. settings_apply of that window
# (834989c3 / 9c385cab key tables, simulated) leaves the wizard's apply as the consecutive lines
#   KFB_CONTRAST=1.3 KFB_FLASH=6 KFB_LIGHTF=0 KFB_DARKEN=0 KFB_SMOOTH=2 IDLE_FREEZE=30 SAVER_EXIT_H=8
# settings_migrate_idle removes that IDLE_FREEZE=30 once; a later user choice (moved to the end) or a broken block stays.
# It must work whether or not settings_migrate_saverexit (fix/legacy-field-1126) already removed SAVER_EXIT_H=8, and after it
# ran, that migration's pattern (SAVER_EXIT_H=8 right after the five display lines) must match. Legacy carries the same migration (port; its key table never wrote
# IDLE_FREEZE, so on real legacy devices it only ever finds the line a PRESET / hand edit put there).
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
WIZ='KFB_CONTRAST=1.3
KFB_FLASH=6
KFB_LIGHTF=0
KFB_DARKEN=0
KFB_SMOOTH=2
IDLE_FREEZE=30
SAVER_EXIT_H=8'
# the sibling migration's match (082e3e3f settings_migrate_saverexit)
saverexit_matches() { awk '{ l[NR] = $0 } END { for (i = 6; i <= NR; i++) if (l[i] == "SAVER_EXIT_H=8" && l[i-1] == "KFB_SMOOTH=2" && l[i-2] == "KFB_DARKEN=0" && l[i-3] == "KFB_LIGHTF=0" && l[i-4] == "KFB_FLASH=6" && l[i-5] == "KFB_CONTRAST=1.3") exit 0; exit 1 }' "$1"; }
for r in 834989c3 9c385cab b47353ca; do   # legacy settings.sh of the window: IDLE_FREEZE not in its key table, never written
    git show $r:host/legacy/boot/lib/settings.sh 2>/dev/null | grep -q IDLE_FREEZE && fail "legacy at $r knows IDLE_FREEZE: needs the migration too"
done
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/settings.sh
    fn=$(awk '/^settings_migrate_idle\(\)/,/^}/' $f)
    [ -n "$fn" ] || fail "$h: no settings_migrate_idle"
    grep -A1 '^settings_load() {' $f | grep -q settings_migrate_idle || fail "$h: settings_load does not run the migration first"
    run() { rm -f $T/.migr-idle1126; SYS=$T LOG=$T/log sh -c "t() { echo \"\$*\"; }; $fn
settings_migrate_idle"; }
    # 1. the file the window's settings_apply produced (KFB_INVERT / G_TL were there before)
    printf 'KFB_INVERT=0\nG_TL=none\n%s\n' "$WIZ" > $T/settings.conf; run
    grep -q '^IDLE_FREEZE' $T/settings.conf && fail "$h: wizard IDLE_FREEZE=30 not removed"
    [ "$(grep -c . $T/settings.conf)" = 8 ] && grep -q '^SAVER_EXIT_H=8$' $T/settings.conf || fail "$h: other lines touched"
    grep -q 'setup wizard removed' $T/log && [ -f $T/.migr-idle1126 ] || fail "$h: no log / marker"
    saverexit_matches $T/settings.conf || fail "$h: afterwards settings_migrate_saverexit's pattern does not match"
    # 2. settings_migrate_saverexit ran first (SAVER_EXIT_H=8 gone): still removed
    printf '%s\nKFB_INVERT=1\n' "$WIZ" | grep -v '^SAVER_EXIT_H' > $T/settings.conf; run
    grep -q '^IDLE_FREEZE' $T/settings.conf && fail "$h: not removed when SAVER_EXIT_H was already gone"
    # 3. the user chose 30 later (line moved to the end): kept
    printf '%s\nG_TL=none\nIDLE_FREEZE=30\n' "$WIZ" | sed '6d' > $T/settings.conf; run
    grep -q '^IDLE_FREEZE=30$' $T/settings.conf || fail "$h: a later user choice was removed"
    # 4. a display setting of the block changed later (block broken): kept
    printf '%s\nKFB_FLASH=0\n' "$WIZ" | sed '2d' > $T/settings.conf; run
    grep -q '^IDLE_FREEZE=30$' $T/settings.conf || fail "$h: broken block, but removed"
    # 5. other value: kept; 6. marker: one time only
    printf '%s\n' "$WIZ" | sed 's/IDLE_FREEZE=30/IDLE_FREEZE=60/' > $T/settings.conf; run
    grep -q '^IDLE_FREEZE=60$' $T/settings.conf || fail "$h: IDLE_FREEZE=60 removed"
    printf '%s\n' "$WIZ" > $T/settings.conf; : > $T/.migr-idle1126; SYS=$T sh -c "t() { :; }; $fn
settings_migrate_idle"
    grep -q '^IDLE_FREEZE=30$' $T/settings.conf || fail "$h: ran again despite the marker"
done
echo "IDLE MIGRATION OK"
