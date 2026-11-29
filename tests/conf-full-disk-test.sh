#!/bin/sh
# settings.conf must survive a full disk (field: PW5-class Kindles at 97-100 % where the Android image cannot grow any more).
# Old pattern in cmd.sh (rotate / DNS), storage.sh (auto grow), usb.sh, bt.sh, backup.sh, settings.sh (settings_apply: `cp || : >` fallback):
#   grep -v KEY conf > conf.tmp; echo KEY=v >> conf.tmp; mv conf.tmp conf
# On ENOSPC the tmp is a truncated copy and mv replaced the real file with it: every other setting was lost.
# New: vd_conf_set (common.sh) checks grep's status, the line count and the last newline before it replaces the file.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
for h in pw6 k49 legacy; do
    b=host/$h/boot/lib
    for f in common cmd storage usb bt backup settings; do sh -n $b/$f.sh || fail "$h syntax $f.sh"; done
    # no unchecked rewrite of settings.conf left
    if grep -n '/settings\.conf\.\(tmp\|usb\.tmp\|ub\.tmp\)' $b/*.sh | grep -v '^[^:]*:[0-9]*: *#' | grep -v 'backup.sh' | grep -q .; then fail "$h: settings.conf still rewritten through an unchecked tmp file: $(grep -n '/settings\.conf\.\(tmp\|usb\.tmp\|ub\.tmp\)' $b/*.sh | head -2)"; fi
    grep -q 'type vd_conf_set >/dev/null 2>&1; then' $b/backup.sh || fail "$h: backup.sh does not use vd_conf_set when available"
    grep -q 'cp "\$SYS/settings.conf" "\$sa_tmp" 2>/dev/null || : > "\$sa_tmp"' $b/settings.sh && fail "$h: settings_apply still continues with an empty file when the copy fails"
    f=$T/settings.conf
    out=$(sh -c '
        . '$b'/common.sh >/dev/null 2>&1 || true
        type vd_conf_set >/dev/null 2>&1 || { echo NOHELPER; exit 0; }
        f='$f'
        printf "A=1\nKFB_ROTATE=0\nDNS_MODE=auto\nZ=9" > $f          # no trailing newline on purpose
        vd_conf_set $f KFB_ROTATE 90; echo "rc1=$? $(tr "\n" " " < $f)"
        vd_conf_set $f NEWKEY x;      echo "rc2=$? $(tr "\n" " " < $f)"
        vd_conf_set $f A;             echo "rc3=$? $(tr "\n" " " < $f)"
        : > $f; vd_conf_set $f ONLY 1; echo "rc4=$? $(tr "\n" " " < $f)"
        # disk full: grep reports a write error after a partial copy
        printf "A=1\nB=2\nC=3\nD=4\n" > $f
        grep() { case "$*" in -v*) command grep "$@" | head -n 2; return 2 ;; *) command grep "$@" ;; esac; }
        vd_conf_set $f B 7; echo "rc5=$? $(tr "\n" " " < $f)"
        # disk full without an error status (short write, status 0)
        grep() { case "$*" in -v*) command grep "$@" | head -n 1; return 0 ;; *) command grep "$@" ;; esac; }
        vd_conf_set $f B 7; echo "rc6=$? $(tr "\n" " " < $f)"
        unset -f grep
        echo "left=$(ls '$T' | tr "\n" " ")"
    ' 2>&1)
    echo "$out" | grep -q NOHELPER && fail "$h: no vd_conf_set in common.sh"
    echo "$out" | grep -q '^rc1=0 A=1 DNS_MODE=auto Z=9 KFB_ROTATE=90 $' || fail "$h rc1: $out"
    echo "$out" | grep -q '^rc2=0 A=1 DNS_MODE=auto Z=9 KFB_ROTATE=90 NEWKEY=x $' || fail "$h rc2: $out"
    echo "$out" | grep -q '^rc3=0 DNS_MODE=auto Z=9 KFB_ROTATE=90 NEWKEY=x $' || fail "$h rc3 (delete key): $out"
    echo "$out" | grep -q '^rc4=0 ONLY=1 $' || fail "$h rc4: $out"
    echo "$out" | grep -q '^rc5=1 A=1 B=2 C=3 D=4 $' || fail "$h: full disk (grep error) replaced settings.conf: $out"
    echo "$out" | grep -q '^rc6=1 A=1 B=2 C=3 D=4 $' || fail "$h: short write replaced settings.conf: $out"
    echo "$out" | grep -q '^left=settings.conf $' || fail "$h: temp files left behind: $out"
done
echo "conf-full-disk-test: OK"
