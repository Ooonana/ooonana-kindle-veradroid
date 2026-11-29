#!/bin/sh
# lmk / OOM and our own host helpers (field: 512 MB PW5-class devices under memory pressure):
#  - host_oom_protect (watchdog.sh) gave -800 to cmd / watchdog / guard / sleep / input / epd / slirp / vdkaf / shutw but not to the Bluetooth key
#    bridge (vdbtkeys, bt.pid) nor the USB watcher (usb.pid): the kernel LMK could pick them at adj 0 next to the foreground app;
#  - helpers_supervise restarted the display bridge and the touch front end but nobody restarted a dead vdbtkeys: bt.pid stayed,
#    the process was gone, Bluetooth keyboards / page turners silently stopped until the Kindle was restarted.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/watchdog.sh
    sh -n $f || fail "$h syntax"
    grep -q 'for ho_n in cmd watchdog guard sleep input epd slirp vdkaf shutw bt usb vdmemd; do' $f || fail "$h: host_oom_protect does not cover the bluetooth bridge and the usb watcher"
    awk '/^helpers_supervise\(\)/,/^}/' $f > $T/hs.sh
    W=$T/w.$h; mkdir -p $W; LOG=$T/log.$h; : > $LOG
    out=$(W=$W LOG=$LOG sh -c '
        t() { echo "$*" >> $LOG; }
        alive() { [ -f "$1" ] || return 1; _ap=$(cat "$1" 2>/dev/null); [ -n "$_ap" ] && kill -0 "$_ap" 2>/dev/null; }
        bt_late_start() { echo started >> $W/bt.started; }
        VD=/nonexistent
        . '$T'/hs.sh
        run() { helpers_supervise; sleep 1; echo "$1 started=$(cat $W/bt.started 2>/dev/null | wc -l | tr -d " ")"; }
        run none                                  # bridge never started (no bt.pid): nothing to restart
        echo 999999 > $W/bt.pid; run dead1; run dead2; run dead3; run dead4   # killed: restarted, at most 3 times per boot
        rm -f $W/bt.started $W/bt.restarts; touch $W/frozen; run frozen        # Kindle in front: leave it
        rm -f $W/frozen; rm -f $W/bt.pid; run stopped                           # bt_stop removed bt.pid on purpose
        sleep 30 & echo $! > $W/bt.pid; run alive; kill $!' 2>&1)
    echo "$out" | grep -q '^none started=0$' || fail "$h: restarted a bridge that was never started: $out"
    echo "$out" | grep -q '^dead1 started=1$' || fail "$h: dead vdbtkeys not restarted: $out"
    echo "$out" | grep -q '^dead3 started=3$' || fail "$h: not restarted up to 3 times: $out"
    echo "$out" | grep -q '^dead4 started=3$' || fail "$h: restart loop not capped: $out"
    echo "$out" | grep -q '^frozen started=0$' || fail "$h: restarted while the Kindle UI is in front: $out"
    echo "$out" | grep -q '^stopped started=0$' || fail "$h: restarted a bridge that was switched off: $out"
    echo "$out" | grep -q '^alive started=0$' || fail "$h: restarted a running bridge: $out"
    grep -q 'bluetooth key bridge' $LOG || fail "$h: restart not logged"
done
echo "bt-bridge-lmk-test: OK"
