#!/bin/sh
# settings_migrate_saverexit (host/{pw6,k49,legacy}/boot/lib/settings.sh): only the setup wizard's SAVER_EXIT_H=8 goes, once.
#   sh tests/saverexit-migrate-test.sh
cd "$(dirname "$0")/.." || exit 1
fail=0; n=0
for l in pw6 k49 legacy; do
    T=$(mktemp -d); SYS=$T; t() { :; }
    eval "$(sed -n '/^settings_migrate_saverexit()/,/^}/p' host/$l/boot/lib/settings.sh)"
    W6='KFB_CONTRAST=1.3
KFB_FLASH=6
KFB_LIGHTF=0
KFB_DARKEN=0
KFB_SMOOTH=2'
    check() { # name, settings.conf content, expect (kept|gone)
        rm -f $SYS/.migr-saverexit1126; printf '%s\n' "$2" > $SYS/settings.conf
        settings_migrate_saverexit
        if grep -q '^SAVER_EXIT_H=8$' $SYS/settings.conf; then got=kept; else got=gone; fi
        n=$((n + 1)); [ "$got" = "$3" ] || { fail=$((fail + 1)); echo "FAIL $l $1: $got, want $3"; }
        [ -f $SYS/.migr-saverexit1126 ] || { fail=$((fail + 1)); echo "FAIL $l $1: no marker"; }
    }
    check wizard "TIME_12_24=12
$W6
SAVER_EXIT_H=8
IDLE_FREEZE=0" gone
    check wizard-last "$W6
SAVER_EXIT_H=8" gone
    check user-later "$W6
IDLE_FREEZE=0
WIFI_PS=on
SAVER_EXIT_H=8" kept
    check smooth-changed "KFB_CONTRAST=1.3
KFB_FLASH=6
KFB_LIGHTF=0
KFB_DARKEN=0
SAVER_EXIT_H=8
KFB_SMOOTH=3" kept
    check user-only "SAVER_EXIT_H=8" kept
    # 834989c3 / 9c385cab 真跑出来的顺序：IDLE_FREEZE 夹在 KFB_SMOOTH=2 和 SAVER_EXIT_H=8 之间（IDLE_FREEZE 迁移还没跑）
    check wizard-idle30 "$W6
IDLE_FREEZE=30
SAVER_EXIT_H=8" gone
    check wizard-idle0 "$W6
IDLE_FREEZE=0
SAVER_EXIT_H=8" gone
    check idle-user-value "$W6
IDLE_FREEZE=60
SAVER_EXIT_H=8" kept
    # IDLE_FREEZE=30 一行留着（那是另一个迁移的事）
    printf '%s\nIDLE_FREEZE=30\nSAVER_EXIT_H=8\nX=1\n' "$W6" > $SYS/settings.conf; rm -f $SYS/.migr-saverexit1126; settings_migrate_saverexit
    n=$((n + 1)); [ "$(tail -2 $SYS/settings.conf | tr '\n' ' ')" = "IDLE_FREEZE=30 X=1 " ] || { fail=$((fail + 1)); echo "FAIL $l: idle line not kept: $(tr '\n' ' ' < $SYS/settings.conf)"; }
    # once: marker present -> wizard pattern is left alone
    printf '%s\nSAVER_EXIT_H=8\n' "$W6" > $SYS/settings.conf; settings_migrate_saverexit
    n=$((n + 1)); grep -q '^SAVER_EXIT_H=8$' $SYS/settings.conf || { fail=$((fail + 1)); echo "FAIL $l: ran twice"; }
    # other lines untouched
    printf 'A=1\n%s\nSAVER_EXIT_H=8\nB=2\n' "$W6" > $SYS/settings.conf; rm -f $SYS/.migr-saverexit1126; settings_migrate_saverexit
    n=$((n + 1)); [ "$(tr '\n' ' ' < $SYS/settings.conf)" = "A=1 KFB_CONTRAST=1.3 KFB_FLASH=6 KFB_LIGHTF=0 KFB_DARKEN=0 KFB_SMOOTH=2 B=2 " ] || { fail=$((fail + 1)); echo "FAIL $l: other lines changed: $(tr '\n' ' ' < $SYS/settings.conf)"; }
    rm -rf "$T"
done
# the shipped default is 0 (no auto-exit) in every host variant; an explicit user value (4 / 8 / 24, not the wizard block) survives
for l in pw6 k49 legacy; do
    n=$((n + 1)); d=$(sed -n 's/^    SAVER_EXIT_H=\([0-9]*\) .*/\1/p' host/$l/boot/lib/settings.sh | head -1)
    [ "$d" = 0 ] || { fail=$((fail + 1)); echo "FAIL $l: default SAVER_EXIT_H is '$d', want 0"; }
    T=$(mktemp -d); SYS=$T; t() { :; }
    eval "$(sed -n '/^settings_migrate_saverexit()/,/^}/p' host/$l/boot/lib/settings.sh)"
    for v in 4 8 24; do
        printf 'TIME_12_24=12\nSAVER_EXIT_H=%s\n' $v > $SYS/settings.conf; rm -f $SYS/.migr-saverexit1126; settings_migrate_saverexit
        n=$((n + 1)); grep -q "^SAVER_EXIT_H=$v\$" $SYS/settings.conf || { fail=$((fail + 1)); echo "FAIL $l: explicit SAVER_EXIT_H=$v removed"; }
    done
    rm -rf "$T"
done
[ $fail = 0 ] && echo "saverexit-migrate-test: ok ($n checks)" || { echo "saverexit-migrate-test: $fail of $n failed"; exit 1; }
