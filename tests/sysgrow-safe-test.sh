#!/bin/sh
# Legacy boot-time system-disk grow (host/legacy/boot/lib/sysgrow.sh), device audit 2026-11-26:
#  - e2fsck / resize2fs used to run under a timeout: a killed resize2fs left a half-grown filesystem that storage_mount then
#    mounted. Now they are never killed (sg_run_nokill only logs when they run long).
#  - resize2fs fails, filesystem still at the old size -> file cut back, state/sysgrow.retry written, mount allowed.
#  - resize2fs fails and the filesystem is stuck in between / e2fsck cannot repair -> sg_start_grow returns 1, st_recover
#    returns 1 (storage_mount does not mount), the in-progress marker stays for the next start.
#  - the same from/to failing SG_RETRY_MAX times stops automatic retries; the plan is re-checked against the cap.

cd "$(dirname "$0")/.."
L=host/legacy/boot/lib
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; ck() { if [ "$2" = "$3" ]; then :; else echo "FAIL: $1: got [$3], want [$2]"; fail=1; fi; }
sh -n $L/sysgrow.sh && sh -n $L/storage.sh || { echo "FAIL: syntax"; exit 1; }
grep -q 'sg_tmo $SG_FSCK_TMO\|sg_tmo $SG_RESIZE_TMO' $L/sysgrow.sh && { echo "FAIL: e2fsck / resize2fs still run under a killing timeout"; fail=1; }

# --- harness: real storage.sh + sysgrow.sh, file/fs sizes simulated in $T
mkdir -p $T/vd/boot/lib $T/bin; cp $L/sysgrow.sh $T/vd/boot/lib/
VD=$T/vd; SYS=$T/sys; SYSTEM_IMG=$T/system.img; : > $SYSTEM_IMG; W=$T/w; X=$T/x; mkdir -p $W
. $L/storage.sh
ST_STATE=$T/resize.state; ST_PENDING=$T/resize.pending; ST_LAST=$T/resize.last; ST_NOTIFY=$T/resize.notify; ST_LOG=$T/resize.log
ST_LOCK=$T/resize.lock; SG_CONF=$T/sysgrow.conf; SG_AUTO=$T/storage.auto; SG_SKIP=$T/sysgrow.skip; SG_RETRY=$T/sysgrow.retry
SG_ILOCK=$T/install.lock; SG_POLL=1; SG_FSCK_TMO=1; SG_RESIZE_TMO=1
fsck_ok() {
cat > $T/bin/e2fsck <<EOF
#!/bin/sh
echo e2fsck >> $T/calls
exit 0
EOF
chmod +x $T/bin/e2fsck
}
fsck_ok
cat > $T/bin/resize2fs <<EOF
#!/bin/sh
echo resize2fs >> $T/calls
case "\$(cat $T/resize.mode 2>/dev/null)" in
    slow) sleep 3; cat $T/img.mb > $T/fs.mb; touch $T/resize.done; exit 0 ;;
    failold) exit 1 ;;
    failmid) echo 1700 > $T/fs.mb; [ -f $T/resize.once ] && exit 1; touch $T/resize.once; exit 1 ;;
    *) cat $T/img.mb > $T/fs.mb; exit 0 ;;
esac
EOF
chmod +x $T/bin/e2fsck $T/bin/resize2fs
st_tool() { echo $T/bin/$1; }
st_img_mb() { cat $T/img.mb; }
st_fs_kb() { echo $(( $(cat $T/fs.mb) * 1024 )); }
sg_extend() { echo "$1" > $T/img.mb; }
st_cut() { [ "$(st_fs_kb)" -le $(($1 * 1024)) ] || return 1; echo "$1" > $T/img.mb; }
st_calc() { ST_IMG=$(st_img_mb); ST_ALLOC=$ST_IMG; ST_KTOTAL=8000; ST_KFREE=4000; ST_FS_FREE=100; ST_FS_USED=$ST_IMG; }
st_isfat() { return 0; }
st_mounted() { return 1; }
img_loops() { :; }
st_battery_ok() { return 0; }
st_notify() { :; }
reset() { echo 1024 > $T/img.mb; echo 1024 > $T/fs.mb; rm -f $T/calls $ST_STATE $SG_RETRY $SG_SKIP $T/resize.done $T/resize.once; echo "$1" > $T/resize.mode; fsck_ok; }
exec 2>/dev/null   # macOS has no /proc/self/stat (st_lock)
ST_START=1; ST_OWNER=

# 1. slow resize2fs: waited for, never killed
reset slow
sg_start_grow; ck "slow resize rc" 0 $?
ck "slow resize finished (not killed)" yes "$([ -f $T/resize.done ] && echo yes)"
ck "slow resize result" 1536 "$(cat $T/fs.mb)"
ck "marker removed" no "$([ -f $ST_STATE ] && echo yes || echo no)"
grep -q 'still running after' $ST_LOG || { echo "FAIL: no 'still running' log line for the slow resize2fs"; fail=1; }

# 2. resize2fs fails, filesystem still at the old size -> back to the old size, retry marked, mount allowed
reset failold
sg_start_grow; ck "failold rc" 0 $?
ck "failold image cut back" 1024 "$(cat $T/img.mb)"
ck "failold retry" "1024 1536 1 resize2fs" "$(cat $SG_RETRY 2>/dev/null)"
ck "failold marker removed" no "$([ -f $ST_STATE ] && echo yes || echo no)"

# 3. retries stop after SG_RETRY_MAX failures of the same from/to
echo "1024 1536 3 resize2fs" > $SG_RETRY; rm -f $T/calls
sg_start_grow; ck "after 3 failures rc" 0 $?
ck "after 3 failures nothing ran" "" "$(cat $T/calls 2>/dev/null)"
grep -q 'not trying again automatically' $ST_LOG || { echo "FAIL: no log line when retries are exhausted"; fail=1; }

# 4. resize2fs fails and leaves the filesystem in between (twice) -> do not mount, marker kept
reset failmid
sg_start_grow; ck "failmid rc (no mount)" 1 $?
ck "failmid marker kept" yes "$([ -f $ST_STATE ] && echo yes)"
grep -q 'NOT mounting' $ST_LOG || { echo "FAIL: no 'NOT mounting' log line"; fail=1; }

# 5. resize2fs fails and e2fsck cannot repair -> st_recover returns 1 (storage_mount does not mount)
reset failold; : > $T/calls
cat > $T/bin/e2fsck <<EOF
#!/bin/sh
echo e2fsck >> $T/calls
# the first (pre-grow) check passes, later ones fail
[ "\$(grep -c e2fsck $T/calls)" -le 1 ] && exit 0
exit 8
EOF
chmod +x $T/bin/e2fsck
st_recover; ck "unrepairable after resize: st_recover rc" 1 $?
ck "unrepairable marker kept" yes "$([ -f $ST_STATE ] && echo yes)"

# 6. cap: a plan over the limit is refused
reset ok
st_calc() { ST_IMG=$(st_img_mb); ST_ALLOC=$ST_IMG; ST_KTOTAL=8000; ST_KFREE=4000; ST_FS_FREE=100; ST_FS_USED=$ST_IMG; }
SG_KEEP=800; ck "cap ok 1536" 0 "$(st_calc; sg_cap_ok 1536; echo $?)"
ck "cap over target" 1 "$(st_calc; SG_KEEP=800; sg_cap_ok 2048; echo $?)"
ck "cap over kindle keep" 1 "$(st_calc; SG_KEEP=3800; sg_cap_ok 1536; echo $?)"
ck "cap over fat" 1 "$(st_calc; SG_KEEP=0; SG_TARGET=8000; sg_cap_ok 4096; echo $?)"
# a normal grow still works and logs the limit
reset ok
sg_start_grow; ck "normal grow rc" 0 $?
ck "normal grow size" 1536 "$(cat $T/fs.mb)"
grep -q 'limit: target 1536 MB' $ST_LOG || { echo "FAIL: grow log line does not state the limit"; fail=1; }
ck "retry cleared on success" no "$([ -f $SG_RETRY ] && echo yes || echo no)"

[ $fail = 0 ] && echo "sysgrow-safe-test OK"
exit $fail
