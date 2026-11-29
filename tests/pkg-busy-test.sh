#!/bin/sh
# pkg_busy (host/*/boot/lib/freeze.sh) decides whether the screensaver freezes Android and whether idle freeze may run.
# Field report 11-26 (PW5 / KT6 "battery drains fast after updating"): since 1.54 it counted the precompile worker as busy as
# soon as it was alive. The worker lives for hours while it only waits (app in front, memory, battery < 20 %, frozen), so the
# screensaver left Android running all night. Only a real install / a compile that is running may keep Android awake.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
cmp -s host/pw6/boot/lib/freeze.sh host/k49/boot/lib/freeze.sh || fail "host/k49/boot/lib/freeze.sh differs from host/pw6"
T=$(mktemp -d) || exit 2
sleep 300 & SP=$!
trap 'kill $SP 2>/dev/null; rm -rf "$T"' EXIT
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/freeze.sh
    sh -n $f || fail "syntax $f"
    rm -rf $T/w $T/x $T/s; mkdir -p $T/w $T/x/ctl $T/s/data/app
    out=$(W=$T/w X=$T/x SYS=$T/s SP=$SP sh -c '
        alive() { _p=$(cat "$1" 2>/dev/null); [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; }
        pgrep() { return 1; }
        . '$f'
        r() { if pkg_busy; then echo "$1=busy"; else echo "$1=idle"; fi; }
        r nothing
        echo $SP > $W/compile.pid
        printf "state=waiting\ncode=foreground\n" > $X/ctl/compile.status; r worker-waiting-fg
        printf "state=paused\ncode=battery\n" > $X/ctl/compile.status; r worker-paused-battery
        printf "state=running\ncode=running\n" > $X/ctl/compile.status; r worker-running
        echo 999999 > $W/compile.pid; r stale-running-status
        rm -f $W/compile.pid $X/ctl/compile.status
        echo $SP > $W/installing; r installing; rm -f $W/installing
        echo $SP > $W/aot.pid; r aot; rm -f $W/aot.pid
    ' 2>&1)
    exp="nothing=idle worker-waiting-fg=idle worker-paused-battery=idle worker-running=busy stale-running-status=idle installing=busy aot=busy"
    got=$(echo $out)
    [ "$got" = "$exp" ] || fail "$h pkg_busy: got [$got], want [$exp]"
done
# the screensaver and idle freeze must keep asking pkg_busy (not their own narrower / wider lists)
for h in pw6 k49; do
    grep -q 'if pkg_busy || \[ -f \$W/fwd.id \]' host/$h/boot/lib/sleep.sh || fail "$h sleep_apply does not use pkg_busy"
    grep -q 'pkg_busy && return 0' host/$h/boot/lib/idle.sh || fail "$h idle_tick does not use pkg_busy"
done
# VeraHome / VeraIME are compiled by home_aot; queued for the background worker they kept it waiting for good (the desktop
# never exits), and with the worker alive the screensaver never froze Android (pw5-5192 emulator, 1.56).
cmp -s host/pw6/boot/lib/compile.sh host/k49/boot/lib/compile.sh || fail "host/k49/boot/lib/compile.sh differs from host/pw6"
for h in pw6 k49 legacy; do
    rm -rf $T/w; mkdir -p $T/w
    q=$(W=$T/w X=$T/x SYS=$T/s sh -c '
        . host/'$h'/boot/lib/compile.sh 2>/dev/null
        t() { :; }; compile_needed() { return 0; }; CQ=$W/compile.queue
        for p in com.veradroid.home com.veradroid.ime com.dragon.read; do compile_enqueue $p; done
        compile_enqueue com.veradroid.home force
        tr "\n" " " < $CQ' 2>&1)
    [ "$q" = "com.dragon.read " ] || fail "$h compile_enqueue queued [$q], want only com.dragon.read"
done
echo "pkg-busy-test: ok"
