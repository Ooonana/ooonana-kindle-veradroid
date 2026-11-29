#!/bin/sh
# Watchdog touch front-end restart (helpers_supervise in host/*/boot/lib/watchdog.sh), device audit 2026-11-26:
# it used to `rm -f $ci/event1[0-9]` in the container's /dev/input, which also deleted the Bluetooth keyboard / page-turner
# nodes (bt.sh publishes them as event3 / event10-15). Now only the nodes listed in $W/input.nodes (made by an earlier
# restart) are removed, and new nodes are made from event20 up, skipping names in use.
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for l in pw6 k49 legacy; do
    f=host/$l/boot/lib/watchdog.sh
    sh -n $f || { echo "FAIL: $f syntax"; fail=1; continue; }
    grep -q 'rm -f $ci/event1\[0-9\]' $f && { echo "FAIL: $l: still removes every event1x node (Bluetooth nodes too)"; fail=1; }
    sed -n '/for e in $(cat $W\/input.nodes/,/touch front end restarted/p' $f | sed "s#/sys/class/input/#$T/sys/#" > $T/snip.sh
    [ -s $T/snip.sh ] || { echo "FAIL: $l: no input.nodes bookkeeping"; fail=1; continue; }
    rm -rf $T/ci $T/w $T/sys; mkdir -p $T/ci $T/w $T/sys/event5 $T/sys/event6
    echo 13:69 > $T/sys/event5/dev; echo 13:70 > $T/sys/event6/dev
    : > $T/ci/event0; : > $T/ci/event1; : > $T/ci/event10; : > $T/ci/event3   # boot nodes + Bluetooth nodes
    : > $T/ci/event20; : > $T/ci/event21; echo "event20" > $T/w/input.nodes      # event20 = ours (last restart); event21 = not ours
    out=$(
        ci=$T/ci; W=$T/w; KFB_TOUCH=/dev/input/event5; KFB_KEYS_VIRT=/dev/input/event6
        mknod() { : > "$3"; }
        t() { echo "$*" > $T/log; }
        . $T/snip.sh
        ls $T/ci | tr '\n' ' '
    )
    want="event0 event1 event10 event20 event21 event22 event3 "
    [ "$out" = "$want" ] || { echo "FAIL: $l: nodes after restart [$out], want [$want]"; fail=1; }
    [ "$(tr '\n' ' ' < $T/w/input.nodes)" = "event20 event22 " ] || { echo "FAIL: $l: input.nodes [$(tr '\n' ' ' < $T/w/input.nodes)]"; fail=1; }
done
grep -q 'event10 event11 event12 event13 event14 event15' host/pw6/boot/lib/bt.sh || echo "note: bt.sh node names changed; re-check the ranges"
[ $fail = 0 ] && echo "input-restart-nodes-test OK"
exit $fail
