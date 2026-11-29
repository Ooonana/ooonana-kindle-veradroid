#!/bin/sh
# fix/input-display-1126 (Scribe diag 2026-11-25 "电量显示bug": Android / VeraHome stuck at 83 % while the Kindle was at 62 %,
# because the watchdog - the only thing that pokes the battery uevent - had been killed). status_write (every time the
# desktop / panel asks for the status) now also writes "change" to the battery's uevent so healthd re-reads it: only the
# Battery supply, not while Android is frozen, not for drivers with >= 28 uevent lines (max77796 powerd overflow guard).
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
for h in pw6 k49; do
    f=host/$h/boot/lib/status.sh
    sh -n $f || fail "syntax $f"
    grep -q '^status_write() {$' $f && awk '/^status_write\(\) \{/{getline; print; exit}' $f | grep -q 'status_bat_poke' || fail "$h: status_write does not poke the battery first"
    rm -rf $T/*; mkdir -p $T/ps/bat $T/ps/ac $T/ps/big $T/w
    echo Battery > $T/ps/bat/type; echo Mains > $T/ps/ac/type; echo Battery > $T/ps/big/type
    : > $T/ps/bat/uevent; : > $T/ps/ac/uevent; seq 1 31 > $T/ps/big/uevent
    run() { W=$T/w BAT_PS_DIR=$T/ps sh -c ". $f; status_bat_poke"; }
    run; [ "$(cat $T/ps/bat/uevent)" = change ] || fail "$h: battery not poked"
    [ -s $T/ps/ac/uevent ] && fail "$h: non-battery supply poked"
    [ "$(wc -l < $T/ps/big/uevent | tr -d " ")" = 31 ] && ! grep -q change $T/ps/big/uevent || fail "$h: >= 28-line uevent poked"
    : > $T/ps/bat/uevent; touch $T/w/saver_frozen; run; [ -s $T/ps/bat/uevent ] && fail "$h: poked while frozen"
    rm -f $T/w/saver_frozen; touch $T/w/frozen; run; [ -s $T/ps/bat/uevent ] && fail "$h: poked while frozen"
done
echo "STATUS BATTERY POKE OK"
