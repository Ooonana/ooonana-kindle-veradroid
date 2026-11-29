#!/bin/sh
# Network self-check false positives (field diagnostics 11-17..11-26, KO3 / PW5 class devices):
#  - the resume check probed while wlan0 was being rebuilt, failed, and then restarted slirp / killed netd on the brand-new network
#    ("android cannot reach the internet ... repairing" immediately followed by "kindle network changed", then the change check passed);
#  - a change that arrived while a check was running was dropped (net_heal_kick returned), so the next look was 10 minutes later;
#  - on a network that stays unreachable (captive portal, only some sites allowed) the periodic check restarted slirp every 10 minutes
#    and cut every running download;
#  - the probe only tried three .cn hosts: on a network that blocks those, Android was declared offline.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
for h in pw6 k49 legacy; do
    n=host/$h/boot/lib/network.sh
    sh -n $n || fail "$h syntax"
    grep -q 'NET_PROBE_HOSTS=.*cp.cloudflare.com' $n || fail "$h: probe list has no host outside the .cn sites"
    W=$T/w.$h; X=$W/kfb; mkdir -p $X; LOG=$T/log.$h; : > $LOG
    out=$(W=$W X=$X LOG=$LOG sh -c '
        t() { echo "$*" >> $LOG; }
        vd_slog() { echo "SLOG $*" >> $LOG; }
        sleep() { :; }
        NET_SETTLE_S=0; : > $W/booted
        . '$n'
        SIGF=$W/sig; echo "wlan0 10 10.0.0.5/24 10.0.0.1 10.0.0.1," > $SIGF
        net_sig() { cat $SIGF; }
        net_host_up() { return 0; }
        net_frozen() { return 1; }
        net_slirp_dns() { :; }
        restarts=0
        net_slirp_restart() { restarts=$((restarts + 1)); echo restart >> $W/restarts; }
        # 1. the network changes while the probe runs -> no repair, a re-check is queued
        net_probe() { echo "wlan0 11 10.0.0.5/24 10.0.0.1 10.0.0.1," > $SIGF; return 1; }
        net_heal resume; rc=$?
        echo "CASE1 rc=$rc again=$(cat $W/netheal.again 2>/dev/null) restarts=$(cat $W/restarts 2>/dev/null | wc -l | tr -d " ") repairing=$(grep -c "cannot reach" $LOG)"
        rm -f $W/netheal.again
        # 2. network really unreachable: one repair for resume; the periodic check on the same network must not restart slirp again
        net_probe() { return 1; }
        net_heal resume; echo "CASE2 restarts=$(cat $W/restarts 2>/dev/null | wc -l | tr -d " ") fail=$(cat $W/net.fail 2>/dev/null | cut -d" " -f1,2)"
        net_heal periodic; echo "CASE3 restarts=$(cat $W/restarts 2>/dev/null | wc -l | tr -d " ")"
        # 3. a new network (or a real change event) is repaired again
        echo "wlan0 12 10.0.1.5/24 10.0.1.1 10.0.1.1," > $SIGF
        net_heal periodic; echo "CASE4 restarts=$(cat $W/restarts 2>/dev/null | wc -l | tr -d " ")"
        net_heal change;   echo "CASE5 restarts=$(cat $W/restarts 2>/dev/null | wc -l | tr -d " ")"
        # 4. probe works again -> failure memory cleared
        net_probe() { NP_OK=x; return 0; }
        net_heal periodic; echo "CASE6 fail=$(ls $W/net.fail 2>/dev/null | wc -l | tr -d " ")"
        # 5. android not running (probe status 2): not a network problem, no repair
        net_probe() { return 2; }; r0=$(cat $W/restarts | wc -l | tr -d " ")
        net_heal resume; echo "CASE7 restarts=$(( $(cat $W/restarts | wc -l | tr -d " ") - r0 ))"
    ' 2>&1)
    echo "$out" | grep -q '^CASE1 rc=0 again=change restarts=0 repairing=0$' || fail "$h case 1 (network changed during the probe): $(echo "$out" | grep CASE1)"
    echo "$out" | grep -q '^CASE2 restarts=1 fail=' || fail "$h case 2 (real failure repaired once): $(echo "$out" | grep CASE2)"
    echo "$out" | grep -q '^CASE3 restarts=1$' || fail "$h case 3 (periodic check restarted slirp again on the same network): $(echo "$out" | grep CASE3)"
    echo "$out" | grep -q '^CASE4 restarts=2$' || fail "$h case 4 (a different network is repaired again, the back-off is per network): $(echo "$out" | grep CASE4)"
    echo "$out" | grep -q '^CASE5 restarts=3$' || fail "$h case 5 (a network change must be repaired): $(echo "$out" | grep CASE5)"
    echo "$out" | grep -q '^CASE7 restarts=0$' || fail "$h case 7 (android not running was repaired as a network failure): $(echo "$out" | grep CASE7)"
    echo "$out" | grep -q '^CASE6 fail=0$' || fail "$h case 6 (failure memory not cleared): $(echo "$out" | grep CASE6)"
    # a change arriving while a check runs is queued (the old code just returned)
    rm -rf $W/*; mkdir -p $W $X
    out=$(W=$W X=$X LOG=$LOG sh -c '
        t() { :; }
        . '$n'
        net_sig() { echo "wlan0 20 10.0.2.5/24 10.0.2.1 10.0.2.1,"; }
        echo "wlan0 19 10.0.2.5/24 10.0.2.1 10.0.2.1," > $W/netheal.sig
        NET_CHECK=1; mkdir $W/netheal.lock; sleep 30 & echo $! > $W/netheal.lock/pid
        net_heal_kick change
        echo "KICK again=$(cat $W/netheal.again 2>/dev/null)"
        # same network as the running check started on: nothing queued
        rm -f $W/netheal.again; echo "wlan0 20 10.0.2.5/24 10.0.2.1 10.0.2.1," > $W/netheal.sig
        net_heal_kick change
        echo "KICK2 again=$(cat $W/netheal.again 2>/dev/null)"
        kill $(cat $W/netheal.lock/pid)' 2>&1)
    echo "$out" | grep -q '^KICK again=change$' || fail "$h: change during a running check was dropped: $out"
    echo "$out" | grep -q '^KICK2 again=$' || fail "$h: duplicate kick queued a re-check: $out"
    grep -q 'net.fail \$W/netheal.sig \$W/netheal.again' host/$h/boot/stop.sh || fail "$h: stop.sh leaves net check state"
done
echo "net-heal-race-test: OK"
