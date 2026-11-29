#!/bin/sh
# Legacy background-app nice (host/legacy/boot/lib/bgnice.sh), device audit 2026-11-26: the watchdog tick and the
# foreground-change tick from cmd.sh could run at the same time and overwrite each other's saved nice values.
# Now bgnice_tick takes a mkdir lock (holder pid, stale when the holder is gone) and skips when another run holds it;
# bgnice_restore waits for it (max 15 s) and restores anyway.
cd "$(dirname "$0")/.." || exit 2
B=host/legacy/boot/lib/bgnice.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; ck() { if [ "$2" = "$3" ]; then :; else echo "FAIL: $1: got [$3], want [$2]"; fail=1; fi; }
sh -n $B || { echo "FAIL: syntax"; exit 1; }
W=$T/w; mkdir -p $W
t() { :; }
. $B
# replace the real work with a probe that records overlapping runs
bgnice_run() {
    echo x >> $T/running; n=$(wc -l < $T/running | tr -d ' ')
    [ "$n" -gt 1 ] && echo overlap >> $T/overlap
    echo run >> $T/runs; sleep 2
    sed -i.bak '$d' $T/running 2>/dev/null || :
    return 0
}
: > $T/running
bgnice_tick & bgnice_tick & bgnice_tick & wait
ck "no overlapping runs" "" "$(cat $T/overlap 2>/dev/null)"
ck "one run, the others skipped" 1 "$(wc -l < $T/runs | tr -d ' ')"
ck "lock released" no "$([ -d $W/bgnice.lock ] && echo yes || echo no)"
# stale lock (holder gone) is taken over
mkdir $W/bgnice.lock; echo 999999 > $W/bgnice.lock/pid; : > $T/runs
bgnice_tick; ck "stale lock taken over" 1 "$(wc -l < $T/runs | tr -d ' ')"
# lock held by a live process: tick skips, restore waits then runs anyway
sleep 30 & hp=$!
mkdir $W/bgnice.lock; echo $hp > $W/bgnice.lock/pid; : > $T/runs
bgnice_tick; ck "held: tick skipped" 0 "$(wc -l < $T/runs | tr -d ' ')"
( sleep 2; kill $hp ) &
bgnice_restore; ck "restore after the holder went away" 1 "$(wc -l < $T/runs | tr -d ' ')"
kill $hp 2>/dev/null; wait 2>/dev/null
[ $fail = 0 ] && echo "bgnice-lock-test OK"
exit $fail
