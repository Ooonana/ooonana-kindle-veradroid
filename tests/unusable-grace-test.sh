#!/bin/sh
# GitHub #7 #15 #16 (pw6 / k49 / legacy):
#   #7  android_unusable (veradroid.sh): while zygote restarts system_server (10-40 s) a tap on "start" / thaw used to be
#       taken as "Android broken" -> full stop.sh + cold start. Now a 45 s grace from the first time it is seen missing
#       (zygote up, not frozen); after that it is broken. When the system disk does not mount again after that stop,
#       the stop log tail goes to start.log; log_reopen never execs onto a log it cannot open.
#   #15 KUAL start.sh: a failing su no longer ends everything (exec); next su is tried, no su recursion.
#   #16 eips error text: 4 rows of 46 columns (row 3 used to be 48, text after 140 dropped).
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; F() { echo "FAIL: $*"; fail=1; }
for l in pw6 k49 legacy; do
    v=host/$l/boot/veradroid.sh
    sh -n $v || { F "$l syntax"; continue; }
    awk '/^android_unusable\(\)/,/^}/' $v > $T/au.sh
    grep -q 'storage_mount || { tail -c 16384 /tmp/veradroid-stop.log >> "$VD_START_LOG"' $v || F "$l: stop log lost when the system disk does not mount (#7)"
    grep -q '^log_reopen() { if \[ -d "$SYS" \] && .*( : >>"$LOG" ) 2>/dev/null; then exec' $v || F "$l: log_reopen can exec onto an unopenable log"
    grep -q 'rm -rf $W/netheal.lock $W/unusable.since' host/$l/boot/stop.sh || F "$l: stop.sh leaves unusable.since"
    (
        W=$T/w$l; FZ=$T/fz$l; PR=$T/proc$l; VD_TEST_PROC=$PR; P=100
        mkdir -p $W $FZ $PR/100 $PR/101 $PR/102 $PR/103
        t() { :; }; ns_pids() { :; }
        . $T/au.sh
        echo init > $PR/100/comm; echo main > $PR/101/comm; echo surfaceflinger > $PR/102/comm; echo system_server > $PR/103/comm
        echo "1000.5 2000.1" > $PR/uptime; : > $W/booted
        echo "100 101 102 103" > $FZ/cgroup.procs
        c() { if [ "$2" = "$3" ]; then :; else echo "FAIL: $l: $1: got [$3], want [$2]"; exit 1; fi; }
        c "healthy" "" "$(android_unusable)"
        echo "100 101 102" > $FZ/cgroup.procs              # system_server gone, zygote up
        c "restart, t=0" "" "$(android_unusable)"
        echo "1030.0 0" > $PR/uptime; c "restart, t=30" "" "$(android_unusable)"
        echo "1050.0 0" > $PR/uptime; c "still gone at t=50" "system_server is gone" "$(android_unusable)"
        [ -f $W/unusable.since ] && { echo "FAIL: $l: since left after declaring broken"; exit 1; }
        echo "1060.0 0" > $PR/uptime; android_unusable > /dev/null   # new episode starts at 1060
        echo "100 101 102 103" > $FZ/cgroup.procs; echo "1070.0 0" > $PR/uptime
        c "came back" "" "$(android_unusable)"
        [ -f $W/unusable.since ] && { echo "FAIL: $l: since left after recovery"; exit 1; }
        # an old mark (another episode > 5 min ago) does not eat the grace
        echo 100 > $W/unusable.since; echo "100 101 102" > $FZ/cgroup.procs
        c "old mark" "" "$(android_unusable)"
        # no zygote: broken at once; frozen: broken at once
        rm -f $W/unusable.since; echo "100 102" > $FZ/cgroup.procs
        c "no zygote" "system_server is gone" "$(android_unusable)"
        echo "100 101 102" > $FZ/cgroup.procs; : > $W/frozen
        c "frozen" "system_server is gone" "$(android_unusable)"
        rm -f $W/frozen; echo zsh > $PR/100/comm
        c "pid reused" "pid 100 is 'zsh', not the container's init" "$(android_unusable)"
        exit 0
    ) || fail=1
    k=host/$l/kual/start.sh
    sh -n $k || F "$l: KUAL start.sh syntax"
    grep -q 'exec "$su"' $k && F "$l: KUAL start.sh still execs su (#15)"
    grep -q '"$su" -c "VD_KUAL_SU=1 sh /mnt/us/extensions/VeraDroid/start.sh" </dev/null >/dev/null 2>&1 && exit 0' $k || F "$l: KUAL su does not fall through (#15)"
    grep -q '\[ -n "${VD_KUAL_SU:-}" \] || for su in' $k || F "$l: KUAL su can recurse (#15)"
done
unzip -p cloud/static/veradroid-kual.zip extensions/VeraDroid/start.sh 2>/dev/null | cmp -s - host/pw6/kual/start.sh || F "veradroid-kual.zip start.sh is not host/pw6/kual/start.sh"
# #16: run vp_error's eips branch with a long reason and capture the rows
for p in host/pw6/boot/lib/progress.sh cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do
    (
        vp_eips() { printf '%s|%s\n' "$1" "$2" >> $T/rows; }
        vp_en_err() { i=0; s=; while [ $i -lt 19 ]; do s="${s}0123456789"; i=$((i + 1)); done; echo "$s"; }
        rm -f $T/rows
        eval "$(awk '/^vp_error\(\)/,/^}/' $p)"
        VP_ON=1; VP_MODE=eips; vp_error 30 x y >/dev/null 2>&1
        r=$(awk -F'|' '$1 >= 6 { print length($2) }' $T/rows | tr '\n' ' ')
        [ "$r" = "46 46 46 46 " ] || { echo "FAIL: $p: eips error rows are [$r], want 4 x 46 (#16)"; exit 1; }
    ) || fail=1
done
[ $fail = 0 ] && echo "unusable-grace-test OK"
exit $fail
