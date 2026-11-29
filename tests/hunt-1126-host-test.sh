#!/bin/sh
# Host-side checks for bugs found in the 2026-11-26 native / host-script hunt (docs: commit messages of fix/hunt-native-1126).
#  1. the "fwd <port>" command (666 FIFO: any Android app can write it) only opens ports 1024-65535 (pw6 / k49 / legacy)
#  2. host/legacy had no adb_sh_t (webadmin.sh's wireless debugging, tz.sh): every variant that calls it defines it
#  3. status_bat_poke (battery uevent on every status request) exists in all three variants and behaves the same
# Pure shell, no device: run with  sh tests/hunt-1126-host-test.sh
R=$(cd "$(dirname "$0")/.." && pwd)
fails=0
check() { if [ "$1" = 0 ]; then echo "  ok   $2"; else echo "  FAIL $2"; fails=$((fails + 1)); fi; }

echo "== fwd port range"
for v in pw6 k49 legacy; do
    line=$(grep -E '^        fwd\) ' "$R/host/$v/boot/lib/cmd.sh")
    [ -n "$line" ] || { check 1 "$v: fwd) case line found"; continue; }
    for t in "1024 yes" "8080 yes" "8090 yes" "65535 yes" "65536 no" "22 no" "1023 no" "0 no" "80 no" "99999999999 no" "00080 no" "7 no" "abc no" " no"; do
        a=${t% *}; want=${t##* }
        out=$(sh -c '
            numeric() { case "$1" in ""|*[!0-9]*) return 1 ;; esac; }
            fwd_on() { echo OPEN "$1"; }
            a=$1; c=fwd
            case "$c" in
            '"$line"'
            esac' sh "$a")
        got=no; [ "$out" = "OPEN $a" ] && got=yes
        [ "$got" = "$want" ]; check $? "$v: fwd '$a' -> $want"
    done
done

echo "== adb_sh_t defined wherever it is called"
for v in pw6 k49 legacy; do
    uses=$(grep -lE '(^|[^_a-z])adb_sh_t [0-9]' "$R"/host/$v/boot/lib/*.sh "$R"/host/$v/boot/*.sh 2>/dev/null | wc -l | tr -d ' ')
    def=$(grep -lE '^adb_sh_t\(\)' "$R"/host/$v/boot/lib/*.sh | wc -l | tr -d ' ')
    [ "$uses" = 0 ] || [ "$def" -ge 1 ]; check $? "$v: adb_sh_t called in $uses file(s), defined in $def"
done
# the legacy copy must go through the same vd_in / vd_timeout / ART stack set-up as adb_sh there
awk '/^adb_sh_t\(\)/,/^}/' "$R/host/legacy/boot/lib/afterboot.sh" | grep -q 'vd_art_stack' && awk '/^adb_sh_t\(\)/,/^}/' "$R/host/legacy/boot/lib/afterboot.sh" | grep -q 'vd_timeout "\$tt"'
check $? "legacy adb_sh_t: ART stack limit + vd_timeout"
# run it with a fake container prefix: the command must be passed on, and a hung command must be abandoned at the limit
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/t.sh" <<'EOS'
vd_in() { echo "$FAKEPREF"; }
vd_art_stack() { :; }
vd_timeout() { vt=$1; shift; if command -v timeout >/dev/null 2>&1; then timeout "$vt" "$@"; else "$@"; fi; }
EOS
awk '/^adb_sh_t\(\)/,/^}/' "$R/host/legacy/boot/lib/afterboot.sh" >> "$T/t.sh"
printf '#!/bin/sh\nshift; shift\nexec sh -c "$@"\n' > "$T/pref"; chmod +x "$T/pref"    # pref /system/bin/sh -c CMD -> sh -c CMD
out=$(FAKEPREF="$T/pref" sh -c ". $T/t.sh; adb_sh_t 5 'echo hello'" 2>&1)
case "$out" in hello) check 0 "legacy adb_sh_t runs the command ($out)" ;; *) check 1 "legacy adb_sh_t runs the command ($out)" ;; esac
FAKEPREF= sh -c ". $T/t.sh; adb_sh_t 5 'echo x'" >/dev/null 2>&1; [ $? -ne 0 ]; check $? "legacy adb_sh_t with no container: fails, runs nothing on the host"
if command -v timeout >/dev/null 2>&1; then
    s=$(date +%s); FAKEPREF="$T/pref" sh -c ". $T/t.sh; adb_sh_t 1 '/bin/sleep 5'" >/dev/null 2>&1; e=$(date +%s)
    [ $((e - s)) -le 3 ]; check $? "legacy adb_sh_t abandons a hung command at the limit ($((e - s)) s)"
fi

echo "== status_bat_poke"
for v in pw6 k49 legacy; do
    grep -q '^status_bat_poke()' "$R/host/$v/boot/lib/status.sh"; check $? "$v: status_bat_poke defined"
    awk '/^status_write\(\)/{f=1; next} f && /status_bat_poke/{ok=1} f && /^}/{exit} END{exit !ok}' "$R/host/$v/boot/lib/status.sh"; check $? "$v: status_write calls it"
    D="$T/ps-$v"; rm -rf "$D"; mkdir -p "$D/bat1" "$D/bat2" "$D/ac"
    echo Battery > "$D/bat1/type"; : > "$D/bat1/uevent"            # a normal battery: gets the change event
    echo Battery > "$D/bat2/type"; i=0; while [ $i -lt 31 ]; do echo "K$i=V" >> "$D/bat2/uevent"; i=$((i + 1)); done   # max77796: 31 lines, powerd overflows
    echo Mains > "$D/ac/type"; : > "$D/ac/uevent"
    mkdir -p "$D/w"
    run() { sh -c "$(awk '/^status_bat_poke\(\)/,/^}/' "$R/host/$v/boot/lib/status.sh"); W=$D/w BAT_PS_DIR=$D; status_bat_poke"; }
    run
    [ "$(cat "$D/bat1/uevent")" = change ]; check $? "$v: a battery gets 'change'"
    [ ! -s "$D/bat2/uevent" ] || [ "$(wc -l < "$D/bat2/uevent" | tr -d ' ')" = 31 ]; check $? "$v: the 31-line (max77796) battery is left alone"
    [ ! -s "$D/ac/uevent" ]; check $? "$v: a non-battery supply is left alone"
    : > "$D/bat1/uevent"; : > "$D/w/frozen"; run
    [ ! -s "$D/bat1/uevent" ]; check $? "$v: nothing is written while frozen"
done
[ "$fails" = 0 ] && echo "ALL OK" || { echo "$fails FAILED"; exit 1; }
