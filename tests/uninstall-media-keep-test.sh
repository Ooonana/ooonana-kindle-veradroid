#!/bin/sh
# Uninstall blocked by a leftover media-keep (hunt 2026-11-26): if backup/media-keep (the books an earlier uninstall left) or the
# old root-level veradroid-media-keep still existed, host/*/boot/uninstall.sh stopped with "卸载停止" every time, so the user could
# never uninstall (after a re-install the system disk already has data/media, so the installer never consumed media-keep). Now the
# leftover is set aside under a new name (never deleted), uninstall goes on, and a stop puts it back.
cd "$(dirname "$0")/.." || exit 2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for l in pw6 k49 legacy; do
    u=host/$l/boot/uninstall.sh
    sh -n $u || { echo "FAIL $l: syntax"; fail=1; continue; }
    if grep -qE 'fail "\$KEEP 已存在（上一次卸载留下的书还在那里）"' $u; then echo "FAIL $l: still stops on an existing media-keep"; fail=1; fi
    awk '/^# BEGIN vd_keep_aside$/ { p = 1 } p { print } /^# END vd_keep_aside$/ { exit }' $u > $T/blk.sh
    grep -q 'vd_keep_aside()' $T/blk.sh || { echo "FAIL $l: no vd_keep_aside block"; fail=1; continue; }
    grep -E '^fail\(\)' $u > $T/fail.sh
    grep -qE '^vd_keep_aside$' $u || { echo "FAIL $l: vd_keep_aside is never called"; fail=1; }
    # no rm of media-keep.prev anywhere
    grep -E 'rm .*media-keep\.prev' $u && { echo "FAIL $l: deletes the set-aside books"; fail=1; }
    B=$T/$l; mkdir -p $B/backup $B/root
    out=$(
        t() { :; }; say() { :; }
        . $T/blk.sh
        . $T/fail.sh
        KEEP=$B/backup/media-keep; ROOTKEEP=$B/root/veradroid-media-keep; MADEKEEP=0; SYS=$B/sys
        # 1. leftover media-keep (and a root-level one): set aside, nothing lost, no stop
        mkdir -p $KEEP/0 $ROOTKEEP/0; echo bookA > $KEEP/0/a.epub; echo bookB > $ROOTKEEP/0/b.epub
        vd_keep_aside
        [ ! -e $KEEP ] || echo "FAIL $l: media-keep still there"
        [ ! -e $ROOTKEEP ] || echo "FAIL $l: root media-keep still there"
        [ "$(cat $KEEP.prev-*/0/a.epub 2>/dev/null)" = bookA ] || echo "FAIL $l: books of media-keep lost"
        [ "$(cat $KEEP.prev-*-root/0/b.epub 2>/dev/null)" = bookB ] || echo "FAIL $l: books of root media-keep lost"
        [ -n "$KEEPPREV" ] || echo "FAIL $l: KEEPPREV not recorded"
        # 2. a stop after that puts the books back where the installer looks for them
        ( fail "x" "x" ) >/dev/null 2>&1
        [ "$(cat $KEEP/0/a.epub 2>/dev/null)" = bookA ] || echo "FAIL $l: stop did not restore media-keep"
        # 3. nothing to set aside: no-op
        rm -rf $KEEP $B/backup/media-keep.prev-* $ROOTKEEP; KEEPPREV=
        vd_keep_aside; [ -z "$KEEPPREV" ] && [ -z "$(ls $B/backup)" ] || echo "FAIL $l: no-op case changed something"
        # 4. same second twice: a second leftover does not overwrite the first set-aside copy
        mkdir -p $KEEP/0; echo one > $KEEP/0/x; vd_keep_aside; first=$KEEPPREV
        mkdir -p $KEEP/0; echo two > $KEEP/0/x; vd_keep_aside
        [ "$(cat $first/0/x)" = one ] && [ "$(cat $KEEPPREV/0/x)" = two ] && [ "$first" != "$KEEPPREV" ] || echo "FAIL $l: second leftover clobbered the first"
    )
    [ -z "$out" ] || { echo "$out"; fail=1; }
done
[ $fail = 0 ] && echo "uninstall-media-keep-test OK"
exit $fail
