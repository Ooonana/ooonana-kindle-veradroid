#!/bin/sh
# lmkd thresholds after a system_server restart (GitHub #28 #31 #42) and watchdog per-tick savings (#30), pw6 / k49 / legacy:
#  - lmk_send retries vdlmk (2 s / 4 s), LMK_QUIET=1 logs only failures;
#  - after a restart: +20 s as before, then +90 / +180 / +260 s (ActivityManager writes the stock table at systemReady,
#    +72 s .. 4 min after the restart), skipped when Android changed / restarted again / is frozen;
#  - every 5 min a quiet resend, only on low-RAM kernels without the kernel LMK (lmkd only), only in the watchdog's
#    "Android in use" branch (not while frozen / screensaver / idle-frozen: no extra wakeups);
#  - lmk_kernel_tune returns before reading meminfo when there is no kernel LMK, and does not rewrite its own value.
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; F() { echo "FAIL: $*"; fail=1; }
for l in pw6 k49 legacy; do
    b=host/$l/boot/lib
    for f in watchdog memory memkeep; do sh -n $b/$f.sh || F "$l: $f.sh syntax"; done
    wd=$(awk '/^watchdog\(\)/,/^}/' $b/watchdog.sh)
    echo "$wd" | grep -q 'trust_unlock; lmk_restart_steps "$ss" )' || F "$l: no retune steps after a system_server restart"
    echo "$wd" | grep -qF '{ [ -f $W/booted ] || [ ! -f $W/ss.pid ]; } && echo "$ss" > $W/ss.pid' || F "$l: ss.pid is recorded before booted (restart never compensated)"
    awk '/^lmk_restart_steps\(\)/,/^}/' $b/watchdog.sh | grep -q 'for lrs_t in 90 180 260; do' || F "$l: restart steps are not +90/+180/+260 s"
    echo "$wd" | grep -q 'wd_lmkd=; \[ ! -f "${LMK_SYS:-/sys/module/lowmemorykiller/parameters}/minfree" \] && lowmem_ram' || F "$l: periodic resend not limited to low-RAM lmkd-only kernels"
    # the periodic resend must sit inside the "not frozen" branch (no work while the screensaver / freeze is on)
    echo "$wd" | awk '/^        if \[ ! -f \$W\/saver_frozen \] && \[ ! -f \$W\/frozen \]/ && !a { a = NR } /LMK_QUIET=1 lmk_send/ { r = NR }
        /^        fi$/ && a && !e { e = NR } END { exit !(a && r > a && r < e) }' || F "$l: periodic resend is outside the not-frozen branch"
    grep -q '\[ $((wd_up - wd_lmk_t)) -ge 300 \]' $b/watchdog.sh || F "$l: periodic resend is not every 5 min"
    # lmk_send: retries, quiet
    (
        VD=$T/vd$l; mkdir -p $VD/bin $T/p$l/root/dev/socket; P=$l; LOG=$T/log$l; : > $LOG
        cat > $VD/bin/vdlmk <<EOF
#!/bin/sh
n=\$(cat $T/n$l 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > $T/n$l
[ \$n -ge \${VDLMK_OK_AT:-1} ] && { echo "lmkd targets set"; exit 0; }
echo "connect: refused" >&2; exit 1
EOF
        chmod +x $VD/bin/vdlmk
        t() { echo "T: $*" >> $LOG; }; sleep() { :; }; lowmem_ram() { return 0; }
        eval "$(awk '/^lmk_targets\(\)/,/^}/' $b/memkeep.sh)"; eval "$(awk '/^lmk_send\(\)/,/^}/' $b/memkeep.sh)"
        # socket: replace /proc/$P path by a test path
        eval "$(awk '/^lmk_send\(\)/,/^}/' $b/memkeep.sh | sed "s|/proc/\$P/root/dev/socket/lmkd|$T/sock$l|")"
        python3 -c "import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])" $T/sock$l 2>/dev/null || exit 0
        VDLMK_OK_AT=3; export VDLMK_OK_AT; lmk_send
        [ "$(cat $T/n$l)" = 3 ] || { echo "FAIL: $l: vdlmk tried $(cat $T/n$l) times, want 3"; exit 1; }
        grep -q 'T: lmk: lmkd thresholds set' $LOG || { echo "FAIL: $l: success not logged"; exit 1; }
        rm -f $T/n$l; : > $LOG; VDLMK_OK_AT=1; LMK_QUIET=1 lmk_send
        [ -s $LOG ] && { echo "FAIL: $l: quiet resend logged: $(cat $LOG)"; exit 1; }
        rm -f $T/n$l; VDLMK_OK_AT=9; LMK_QUIET=1 lmk_send
        grep -q 'vdlmk failed (3 tries)' $LOG || { echo "FAIL: $l: quiet failure not logged"; exit 1; }
        exit 0
    ) || fail=1
    # lmk_kernel_tune
    (
        W=$T/w$l; mkdir -p $W; LMK_SYS=$T/nolmk$l; LMK_MEMINFO=$T/nomeminfo; t() { :; }
        eval "$(awk '/^lmk_kernel_tune\(\)/,/^}/' $b/memory.sh)"
        lmk_kernel_tune || { echo "FAIL: $l: no kernel LMK: rc"; exit 1; }
        awk '/^lmk_kernel_tune\(\)/,/^}/' $b/memory.sh | awk 'NR <= 4' | grep -q '\[ -f "$LMK_SYS/minfree" \] || return 0' || { echo "FAIL: $l: lmk_kernel_tune reads meminfo before checking the kernel LMK"; exit 1; }
        LMK_SYS=$T/lmk$l; mkdir -p $LMK_SYS; echo "1536,2048,4096,16384,28672,32768" > $LMK_SYS/minfree; echo 0,1,2,4,9,15 > $LMK_SYS/adj
        printf 'MemTotal: 500000 kB\n' > $T/mi; LMK_MEMINFO=$T/mi; _LMK_MEMTOTAL=
        lmk_kernel_tune; [ "$(cat $LMK_SYS/minfree)" = 2048,3072,4096,8192,14336,16384 ] || { echo "FAIL: $l: minfree not set"; exit 1; }
        touch -t 202001010000 $LMK_SYS/minfree $LMK_SYS/adj; m0=$(ls -l --time-style=+%s $LMK_SYS/minfree 2>/dev/null || ls -lT $LMK_SYS/minfree)
        lmk_kernel_tune; m1=$(ls -l --time-style=+%s $LMK_SYS/minfree 2>/dev/null || ls -lT $LMK_SYS/minfree)
        [ "$m0" = "$m1" ] || { echo "FAIL: $l: minfree rewritten although unchanged"; exit 1; }
        exit 0
    ) || fail=1
done
# restart steps (Linux: needs /proc/uptime): sleeps that end at +90 / +180 / +260 s, stop when system_server changed
if [ -r /proc/uptime ]; then
    (
        W=$T/rs; mkdir -p $W; P=$$; echo 4242 > $W/ss.pid
        eval "$(awk '/^lmk_restart_steps\(\)/,/^}/' host/pw6/boot/lib/watchdog.sh)"
        sleep() { echo "$1" >> $T/sl; }; lmk_tune() { echo tune >> $T/tu; }
        lmk_restart_steps 4242
        [ "$(wc -l < $T/tu | tr -d ' ')" = 3 ] || { echo "FAIL: restart steps tuned $(wc -l < $T/tu) times"; exit 1; }
        # the stubbed sleep does not move /proc/uptime: each step sleeps from the same base, so 70 / 160 / 240 (+-1 s)
        s=$(tr '\n' ' ' < $T/sl); set -- $s
        [ $# = 3 ] && [ $(($1 - 70)) -ge -1 ] && [ $(($1 - 70)) -le 1 ] && [ $(($2 - 160)) -ge -1 ] && [ $(($2 - 160)) -le 1 ] &&
            [ $(($3 - 240)) -ge -1 ] && [ $(($3 - 240)) -le 1 ] || { echo "FAIL: restart step sleeps [$s]"; exit 1; }
        rm -f $T/tu; echo 9999 > $W/ss.pid; lmk_restart_steps 4242
        [ -f $T/tu ] && { echo "FAIL: restart steps ran after another restart"; exit 1; }
        echo 4242 > $W/ss.pid; : > $W/frozen; lmk_restart_steps 4242
        [ -f $T/tu ] && { echo "FAIL: restart steps tuned while frozen"; exit 1; }
        exit 0
    ) || fail=1
fi
# #30 wifi_ps_tick: no cut / cat subshells for uptime and counters; busy / idle decisions unchanged (Linux: /proc/uptime)
for l in pw6 k49 legacy; do
    n=host/$l/boot/lib/network.sh
    awk '/^wifi_ps_tick\(\)/,/^}/' $n | grep -q 'cut -d. -f1 /proc/uptime\|$(cat $W/wifi.rx\|$(cat $W/wifi.busy' && F "$l: wifi_ps_tick still forks for uptime / counters (#30)"
    [ -r /proc/uptime ] || continue
    (
        W=$T/wf$l; mkdir -p $W; WIFI_PS=auto
        wifi_dev() { echo lo; }; wifi_ps_off() { echo off >> $T/ps$l; }; wifi_ps_restore() { echo restore >> $T/ps$l; }
        eval "$(awk '/^wifi_ps_tick\(\)/,/^}/' $n)"
        read -r up _ < /proc/uptime; up=${up%%.*}
        echo "$((up - 20)) 0" > $W/wifi.rx                 # 20 s ago nothing received; lo has received more since boot -> busy
        wifi_ps_tick; [ "$(cat $T/ps$l)" = off ] || { echo "FAIL: $l: busy rx did not turn power save off"; exit 1; }
        read -r now0 rx0 < $W/wifi.rx; [ "$now0" -ge "$up" ] && [ -n "$rx0" ] || { echo "FAIL: $l: wifi.rx not updated"; exit 1; }
        : > $W/wifi.ps; echo $((up - 100)) > $W/wifi.busy; rm -f $T/ps$l
        read -r a b < $W/wifi.rx; echo "$a $(cat /sys/class/net/lo/statistics/rx_bytes)" > $W/wifi.rx
        WIFI_BUSY_BPS=999999999 wifi_ps_tick; [ "$(cat $T/ps$l 2>/dev/null)" = restore ] || { echo "FAIL: $l: idle for 100 s did not restore power save"; exit 1; }
        exit 0
    ) || fail=1
done
[ $fail = 0 ] && echo "lmk-retune-test OK"
exit $fail
