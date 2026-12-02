#!/bin/sh
# Audit r108, second batch (fix/wave2-1130). Everything here runs against a fake tree: no emulator, no device.
#   #3  command FIFO: reclaim / appset / compile / dns / localupdate / storage resize need the host secret; half lines left by an app cannot
#       poison the secret line; host-side senders (action.sh) read the secret from $W/cmd.tok; VeraHome files "fifo" requests
#   #4  watchdog: st_auto_tick grows the image in a detached process
#   #5  lipc calls on the command-listener path are bounded; compile runs in the background
#   #6  fw_start_many gives up after 30 s
#   #10 shared framebuffers are 0660 owner system (epd.c, container.sh)
#   #12 afterboot writes state/boot-ok (reclaim keeps rootfs.bak until then: tests/space-reclaim-test.sh)
#   #15 webadmin: ssh / adb / backup verbs are serialised by a directory lock
# Same fixes in host/pw6, host/k49, host/legacy.
cd "$(dirname "$0")/.." || exit 2
R=$(pwd); T=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
fail=0; bad() { echo "FAIL $*"; fail=1; }
now() { date +%s; }

for v in pw6 k49 legacy; do
    c=host/$v/boot/lib/cmd.sh; w=host/$v/boot/lib/webadmin.sh; a=host/$v/boot/action.sh; st=host/$v/boot/lib/storage.sh
    fw=host/$v/boot/lib/framework.sh; ab=host/$v/boot/lib/afterboot.sh; ct=host/$v/boot/lib/container.sh; cm=host/$v/boot/lib/common.sh

    # ---------------------------------------------------------------- static shape
    grep -q 'case "\$c" in reclaim|appset|compile|dns|localupdate|storage)' $c || bad "$v cmd.sh: second gate missing"
    grep -q 'cmd.tok' $c && grep -q 'cmd.tok' $a || bad "$v: cmd.tok is not written / read"
    grep -q "printf '\\\\n%s %s\\\\n' \"\$CMD_TOK\" \"\$\*\"" $w || bad "$v webadmin.sh: wa_trusted does not start with a newline"
    grep -q '^    fifo)     wa_fifo "\$data" ;;' $w || bad "$v webadmin.sh: no fifo verb"
    grep -q 'compile) type compile_cmd >/dev/null 2>&1 && ( compile_cmd "\$a" )' $c || bad "$v cmd.sh: compile still runs in the listener"
    # every lipc call in the listener's synchronous part is bounded
    n=$(sed -n '/^light_set() {/,/^}/p' $c | grep -c 'lipc-' ); u=$(sed -n '/^light_set() {/,/^}/p' $c | grep -c 'vd_timeout 5 lipc-')
    [ "$n" -gt 0 ] && [ "$n" = "$u" ] || bad "$v cmd.sh: light_set has an unbounded lipc call ($u of $n bounded)"
    for k in 'lightauto)' 'warmth)' 'sleeptime)' 'poke|dl.active)'; do
        grep -F "        $k" $c | grep 'lipc-set-prop' | grep -vq 'vd_timeout 5 lipc-set-prop' && bad "$v cmd.sh: $k has an unbounded lipc-set-prop"
    done
    sed -n '/^wifi_set() {/,/^}/p' $cm | grep 'lipc-' | grep -vq 'vd_timeout 5 lipc-' && bad "$v common.sh: wifi_set has an unbounded lipc call"
    grep -q 'st_lock || exit 0' $st && grep -q '</dev/null >/dev/null 2>&1 3>&- &' $st || bad "$v storage.sh: st_auto_tick still grows in the watchdog loop"
    grep -q 'boot-ok' $ab || bad "$v afterboot.sh: no boot-ok marker"
    grep -q 'chmod 0660 \$X/fb2' $ct && grep -q 'chmod 0660 \$X/fb.y8' $ct || bad "$v container.sh: fb2 / fb.y8 are not 0660"
    grep -q 'wa_with ssh wa_sshkeyadd' $w && grep -q 'wa_with adb wa_adbstart' $w && grep -q 'wa_with backup vb_del' $w || bad "$v webadmin.sh: verbs are not serialised"
    grep -q 'wa_with adb wa_adbstop timeout' $w || bad "$v webadmin.sh: the watchdog's adb timeout is not serialised"

    # ---------------------------------------------------------------- #3 the real command listener against a real FIFO
    D=$T/$v; mkdir -p $D/W/kfb/ctl $D/VD $D/bin
    cat > $D/bin/usleep <<'EOF'
#!/bin/sh
sleep 0.1 2>/dev/null || sleep 1
EOF
    chmod +x $D/bin/usleep
    cat > $D/run.sh <<EOF
PATH=$D/bin:\$PATH; W=$D/W; X=$D/W/kfb; VD=$D/VD; SYS=$D/sys; LOG=$D/log
t() { echo "\$*" >> $D/log; }
. $R/$c
do_exit() { echo "RAN exit" >> $D/ran; exit 0; }
do_stop() { echo "RAN stop" >> $D/ran; }
do_restart() { echo "RAN restart" >> $D/ran; }
appprof_set() { echo "RAN appset \$1" >> $D/ran; }
st_num() { return 0; }
st_cmd() { echo "RAN st_cmd \$*" >> $D/ran; }
compile_cmd() { echo "RAN compile \$1" >> $D/ran; }
vd_conf_set() { echo "RAN dns \$3" >> $D/ran; }
settings_load() { :; }; settings_publish() { :; }; dns_apply() { :; }
status_write() { :; }; epd_send() { :; }
cmd_listen
EOF
    ( cd $D && sh $D/run.sh >/dev/null 2>&1 ) &
    i=0; while [ $i -lt 50 ] && [ ! -s $D/W/cmd.tok ]; do sleep 0.1; i=$((i + 1)); done
    tok=$(cat $D/W/cmd.tok 2>/dev/null)
    [ ${#tok} -ge 16 ] || { bad "$v: cmd_listen did not write cmd.tok"; continue; }
    [ "$(ls -l $D/W/cmd.tok | cut -c1-10)" = "-rw-------" ] || bad "$v: cmd.tok is not 0600"
    F=$D/W/kfb/ctl/cmd
    [ "$(ls -l $F | cut -c1-10)" = "prw--w--w-" ] || bad "$v: the FIFO is not 0622 (apps must still be able to write the harmless verbs)"
    # an app (no secret)
    printf 'reclaim\nstorage resize 768\nstorage auto off\nappset com.x|KFB_MODE=1\ncompile all\ndns google\nlocalupdate install\nbadtoken reclaim\n' > $F
    # harmless verbs and the ones Android's own reboot path uses stay open
    printf 'storage info\nstop\nrestart\n' > $F
    sleep 1
    for x in reclaim 'storage' appset compile dns localupdate; do
        grep -q "cmd: '$x' refused from the FIFO" $D/log || bad "$v: '$x' was not refused from the FIFO"
    done
    [ "$(grep -c 'refused from the FIFO' $D/log)" = 7 ] || bad "$v: wrong number of refusals: $(grep -c 'refused from the FIFO' $D/log) (want 7: reclaim, storage resize, storage auto, appset, compile, dns, localupdate)"
    grep -q 'RAN st_cmd info' $D/ran 2>/dev/null || bad "$v: 'storage info' must stay open"
    grep -q 'RAN stop' $D/ran 2>/dev/null && grep -q 'RAN restart' $D/ran 2>/dev/null || bad "$v: stop / restart must stay open (Android's android_reboot writes them)"
    grep -q 'RAN appset\|RAN compile\|RAN dns\|RAN st_cmd resize\|RAN st_cmd auto' $D/ran 2>/dev/null && bad "$v: a gated verb ran without the secret: $(tr '\n' ';' < $D/ran)"
    # with the secret: host senders. First a half line left by an app, then the secret line (the leading newline cuts the junk off)
    printf 'half-a-line' > $F
    printf '\n%s appset com.x|KFB_MODE=1\n' "$tok" > $F
    printf '\n%s storage resize 768\n' "$tok" > $F
    printf '\n%s compile all\n' "$tok" > $F
    printf '\n%s dns google\n' "$tok" > $F
    sleep 1
    grep -q 'RAN appset com.x|KFB_MODE=1' $D/ran 2>/dev/null || bad "$v: appset with the secret did not run (after a half line)"
    grep -q 'RAN st_cmd resize 768' $D/ran 2>/dev/null || bad "$v: storage resize with the secret did not run"
    grep -q 'RAN compile all' $D/ran 2>/dev/null || bad "$v: compile with the secret did not run"
    grep -q 'RAN dns google' $D/ran 2>/dev/null || bad "$v: dns with the secret did not run"
    # without the leading newline the same half line eats the secret: this is what the fix prevents
    printf 'half-a-line' > $F; printf '%s appset com.y|X=1\n' "$tok" > $F; sleep 0.5
    grep -q 'RAN appset com.y' $D/ran 2>/dev/null && bad "$v: sanity check of the poison test failed (half line + secret ran)"
    # action.sh's send(): reads cmd.tok, prefixes it, and starts with a newline
    mkdir -p $D/sx/ctl
    ( W=$D/W; X=$D/sx; echo $$ > $W/cmd.pid; eval "$(grep '^send() {' $a)"; rm -f $D/sx/ctl/cmd; send "stop"; wait ) 2>/dev/null
    out=$(cat $D/sx/ctl/cmd 2>/dev/null | tr '\n' '|')
    [ "$out" = "|$tok stop|" ] || bad "$v action.sh: send() wrote '$out'"
    rm -f $D/W/cmd.tok; ( W=$D/W; X=$D/sx; echo $$ > $W/cmd.pid; eval "$(grep '^send() {' $a)"; rm -f $D/sx/ctl/cmd; send "exit"; wait ) 2>/dev/null
    [ "$(cat $D/sx/ctl/cmd 2>/dev/null)" = exit ] || bad "$v action.sh: without a secret file send() must still send the plain verb"
    printf 'exit\n' > $F; sleep 0.5
    # webadmin: wa_fifo only forwards the gated verbs
    wf() { rm -f $D/sx/ctl/cmd; ( W=$D/W; X=$D/sx; CMD_TOK=$tok; t() { echo "$*" >> $D/walog; }; eval "$(sed -n '/^wa_trusted() {/p;/^wa_fifo() {/,/^}/p' $w)"; wa_fifo "$1" ) >/dev/null 2>&1; cat $D/sx/ctl/cmd 2>/dev/null | tr '\n' '|'; }
    [ "$(wf 'appset com.z|A=1;B=2')" = "|$tok appset com.z|A=1;B=2|" ] || bad "$v webadmin.sh: wa_fifo / wa_trusted wrote '$(wf 'appset com.z|A=1;B=2')'"
    [ "$(wf 'reclaim')" = "|$tok reclaim|" ] || bad "$v webadmin.sh: wa_fifo did not forward reclaim"
    [ -z "$(wf 'stop')" ] && grep -q "'stop' is not a gated verb" $D/walog || bad "$v webadmin.sh: wa_fifo forwarded stop"
    [ -z "$(wf '')" ] || bad "$v webadmin.sh: wa_fifo forwarded an empty line"
done

# ---------------------------------------------------------------- #6 fw_start_many (pw6 / k49 share the code, legacy starts one by one with a limit)
for v in pw6 k49; do
    sed -n '/^fw_start_many() {/,/^}/p' host/$v/boot/lib/framework.sh > $T/fwm.sh
    [ -s $T/fwm.sh ] || { bad "$v: no fw_start_many"; continue; }
    cat > $T/fwdrv.sh <<'EOF'
t() { echo "T $*"; }
usleep() { sleep 0.2 2>/dev/null || sleep 1; }
start() { if [ "$1" = slow ]; then sleep 4; fi; }
. "$1"
FW_START_TICKS=$2
shift 2
fw_start_many "$@"; echo done
EOF
    t0=$(now)
    out=$(sh $T/fwdrv.sh $T/fwm.sh 10 a slow b)
    el=$(( $(now) - t0 ))
    [ "$el" -le 4 ] && [ "$el" -ge 1 ] || bad "$v fw_start_many: a stuck service held it for ${el}s (limit 10 ticks = 2 s)"
    echo "$out" | grep -q 'still starting' || bad "$v fw_start_many: no log line when the wait is cut"
    t0=$(now)
    out=$(sh $T/fwdrv.sh $T/fwm.sh 150 a b c)
    el=$(( $(now) - t0 ))
    [ "$el" -le 2 ] && ! echo "$out" | grep -q 'still starting' || bad "$v fw_start_many: fast services were waited for ${el}s / logged"
    sleep 3     # the slow one finishes after we gave up: it must not leave a marker behind
    ls /tmp/vd-fwsm.* >/dev/null 2>&1 && bad "$v fw_start_many: marker files left in /tmp"
done
n=$(grep -c 'vd_timeout 15 start' host/legacy/boot/lib/framework.sh); [ "$n" -ge 2 ] || bad "legacy framework.sh: start of the Kindle services is not bounded"

# ---------------------------------------------------------------- #5 light_set against a powerd that hangs (needs timeout(1))
if timeout 1 true 2>/dev/null; then
    for v in pw6 k49 legacy; do
        mkdir -p $T/lp/bin; for p in lipc-get-prop lipc-set-prop; do printf '#!/bin/sh\nsleep 30\n' > $T/lp/bin/$p; chmod +x $T/lp/bin/$p; done
        sed -n '/^vd_timeout() {/,/^}/p' host/$v/boot/lib/common.sh > $T/lp/vt.sh
        sed -n '/^light_set() {/,/^}/p' host/$v/boot/lib/cmd.sh | sed 's/vd_timeout 5/vd_timeout 1/g' > $T/lp/ls.sh
        t0=$(now)
        ( PATH=$T/lp/bin:$PATH; t() { :; }; usleep() { :; }; W=$T/lp; . $T/lp/vt.sh; . $T/lp/ls.sh; light_set 5 ) >/dev/null 2>&1
        el=$(( $(now) - t0 ))
        [ "$el" -le 12 ] || bad "$v light_set: hung ${el}s on a powerd that never answers"
    done
else
    echo "skip  light_set hang test (no timeout(1) on this machine)"
fi

# ---------------------------------------------------------------- #4 st_auto_tick returns at once, the grow goes on in the background
for v in pw6 k49 legacy; do
    D=$T/st-$v; mkdir -p $D/bin $D/W
    : > $D/img
    t0=$(now)
    (
        W=$D/W; SYS=$D/sys; SYSTEM_IMG=$D/img; X=$D/W/kfb
        t() { :; }
        . host/$v/boot/lib/storage.sh
        ST_LOCK=$D/W/resize.lock; ST_PENDING=$D/pending; ST_LOG=$D/log; ST_LOW=200
        df() { printf 'Filesystem 1K-blocks Used Available Use%% Mounted\n/dev/x 1 1 51200 1%% /\n'; }
        st_notify_flush() { :; }; st_auto_on() { return 0; }; st_tool() { echo /bin/true; }
        st_calc() { ST_IMG=1000; ST_STEP=512; ST_MAX=4000; ST_CAP=4000; }
        st_online_ok() { return 0; }; st_last() { :; }; st_notify() { :; }; st_img_mb() { echo 1512; }
        st_grow_online() { echo "grow $1" >> $D/grows; sleep 3; echo ok >> $D/grown; return 0; }
        st_auto_tick; echo returned > $D/returned
        sleep 1; [ -d $ST_LOCK ] && echo locked >> $D/mid
        st_auto_tick                     # the next watchdog round while it grows: must not start a second one
        sleep 4
    ) >/dev/null 2>&1
    [ -f $D/returned ] || bad "$v: st_auto_tick did not return"
    [ "$(cat $D/grows 2>/dev/null | wc -l | tr -d ' ')" = 1 ] || bad "$v: st_auto_tick started the grow $(cat $D/grows 2>/dev/null | wc -l) times (want 1)"
    [ -f $D/mid ] || bad "$v: the resize lock was not held while the grow ran"
    [ -f $D/grown ] || bad "$v: the background grow never finished"
    [ -d $D/W/resize.lock ] && bad "$v: the resize lock was left behind"
    el=$(( $(now) - t0 )); [ "$el" -le 12 ] || bad "$v: storage test took ${el}s"
done

# ---------------------------------------------------------------- #15 wa_with
w=host/pw6/boot/lib/webadmin.sh
for v in pw6 k49 legacy; do
    [ "$(sed -n '/^wa_with() {/,/^}/p' host/$v/boot/lib/webadmin.sh | cksum)" = "$(sed -n '/^wa_with() {/,/^}/p' $w | cksum)" ] || bad "$v webadmin.sh: wa_with differs from pw6"
done
D=$T/wa; mkdir -p $D/W
sed -n '/^wa_with() {/,/^}/p' $w > $D/wa_with.sh
(
    W=$D/W; wa_log() { echo "$*" >> $D/walog; }; . $D/wa_with.sh
    # read-modify-write of one file by many concurrent requests: without the lock updates get lost
    add() { cur=$(cat $D/keys 2>/dev/null); sleep 0.1; printf '%s\nkey%s\n' "$cur" "$1" | sed '/^$/d' > $D/keys.tmp.$1; mv $D/keys.tmp.$1 $D/keys; }
    rm -f $D/keys
    for n in 1 2 3 4 5 6; do ( wa_with ssh add $n ) & done; wait
    # a dead owner is taken over, a lock of another class does not block
    mkdir -p $W/wa.lock.adb; echo 99999999 > $W/wa.lock.adb/pid
    wa_with adb echo took-over > $D/takeover
    mkdir -p $W/wa.lock.backup; echo $$ > $W/wa.lock.backup/pid
    wa_with ssh echo other-class > $D/otherclass
) >/dev/null 2>&1
[ "$(wc -l < $D/keys 2>/dev/null | tr -d ' ')" = 6 ] || bad "wa_with: concurrent read-modify-write lost updates ($(wc -l < $D/keys 2>/dev/null) of 6)"
[ "$(cat $D/takeover 2>/dev/null)" = took-over ] || bad "wa_with: did not take over the lock of a dead process"
[ "$(cat $D/otherclass 2>/dev/null)" = other-class ] || bad "wa_with: a lock of another class blocked"
ls -d $D/W/wa.lock.ssh $D/W/wa.lock.adb >/dev/null 2>&1 && bad "wa_with: lock directories left behind"
# wa_adb_tick leaves the adb alone while the web page is switching it
sed -n '/^wa_adb_tick() {/,/^}/p' $w > $D/tick.sh
rm -rf $D/W; mkdir -p $D/W/wa.lock.adb; echo 5 > $D/W/adb.until
( W=$D/W; wa_adbstop() { echo "stopped $*" >> $D/tickrun; }; wa_with() { shift; "$@"; }; WA_UPTIME=/dev/null; . $D/tick.sh; wa_adb_tick )
[ -f $D/tickrun ] && bad "wa_adb_tick closed adb while the web page held the adb lock"
rmdir $D/W/wa.lock.adb; echo 0 > $D/W/adb.until
echo 100 > $D/up; ( W=$D/W; wa_adbstop() { echo "stopped $*" >> $D/tickrun; }; wa_with() { shift; "$@"; }; WA_UPTIME=$D/up; . $D/tick.sh; wa_adb_tick )
grep -q 'stopped timeout' $D/tickrun 2>/dev/null || bad "wa_adb_tick no longer closes adb on time"

# ---------------------------------------------------------------- #10 / VeraHome / harness (static)
grep -q 'open(fby8path, O_RDWR | O_CREAT | O_CLOEXEC, 0660)' display/epd.c && grep -q 'fchmod(sfd, 0660)' display/epd.c || bad "epd.c: shared memory files are not created 0660"
grep -q 'fchmod(fd, 0666)\|fchmod(sfd, 0666)' display/epd.c && bad "epd.c: still resets a shared file to 0666"
S=android/packages/VeraHome/src/com/veradroid/home
grep -q 'static boolean isGated' $S/HostLink.java && grep -q 'HostReq.fireWithId(ctx, "fifo", "", line.trim(), onSent)' $S/HostLink.java \
    && grep -q 'isGated(line) && appCtx != null' $S/HostLink.java || bad "HostLink.java: gated verbs do not go through the fifo request"
for vb in reclaim appset compile dns localupdate; do grep -q "w.equals(\"$vb\")" $S/HostLink.java || bad "HostLink.isGated misses $vb"; done
for v in pw6 k49 legacy; do
    sed -n '/^wa_fifo() {/,/^}/p' host/$v/boot/lib/webadmin.sh | grep -q 'reclaim|appset|compile|dns|localupdate|storage)' || bad "$v wa_fifo list differs from the gate"
done
for v in pw6 k49 legacy; do
    grep -q 'cmd.tok' host/$v/boot/lib/cmd.sh || bad "$v cmd.sh: missing host secret token check"
done

[ $fail = 0 ] && echo "wave2-1130: ok"; exit $fail
