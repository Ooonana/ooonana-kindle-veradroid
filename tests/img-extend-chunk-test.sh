#!/bin/sh
# Installer online grow of the system image (vd_sys_grow_locked in cloud/static/bootstrap.sh and bootstrap-legacy.sh),
# device audit 2026-11-26: the image used to be extended with ONE dd of hundreds of MB. On FAT (no sparse files) that is a
# synchronous zero-fill that can hang 512 MB devices. Now vd_img_extend writes 8 MB chunks (GitHub #3/#4: 32 MB + sync resets a PW4) with a sync after each, checks
# the Kindle's free space before every chunk, pads a non-MB tail first, and stops (file cut back) when space runs out.
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; ck() { if [ "$2" = "$3" ]; then :; else echo "FAIL: $1: got [$3], want [$2]"; fail=1; fi; }
mkdir -p $T/bin
# shims: stat (-c %s / -f -c %T), df -m (free MB from $T/kfree), dd (logs each count=)
cat > $T/bin/stat <<EOF
#!/bin/sh
case "\$1" in
    -f) cat $T/fstype ;;
    -c) wc -c < "\$3" | tr -d ' ' ;;
esac
EOF
cat > $T/bin/df <<EOF
#!/bin/sh
echo "Filesystem 1M-blocks Used Available Use% Mounted"
echo "/dev/x 8000 1 \$(cat $T/kfree) 1% /mnt/base-us"
EOF
REALDD=$(command -v dd)
cat > $T/bin/dd <<EOF
#!/bin/sh
for a in "\$@"; do case "\$a" in count=*) echo "\${a#count=}" >> $T/dd.log ;; esac; done
exec $REALDD "\$@"
EOF
chmod +x $T/bin/*
for B in cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do
    sh -n $B || { echo "FAIL: $B syntax"; fail=1; continue; }
    sed -n '/^# BEGIN vd_sys_room_early$/,/^# END vd_sys_room_early$/p' $B > $T/blk.sh
    grep -q '^vd_img_extend()' $T/blk.sh || { echo "FAIL: $B: no vd_img_extend"; fail=1; continue; }
    awk '/^vd_sys_grow_locked\(\)/,/^}/' $T/blk.sh | grep -q 'vd_img_extend "$1"' || { echo "FAIL: $B: vd_sys_grow_locked does not use vd_img_extend"; fail=1; }
    awk '/^vd_sys_grow_locked\(\)/,/^}/' $T/blk.sh | grep -q 'count=$(($1 - vg_cur))' && { echo "FAIL: $B: one unchunked dd left"; fail=1; }
    (
        PATH=$T/bin:$PATH
        vlog() { echo "$*" >> $T/vlog; }
        . $T/blk.sh
        SYSTEM_IMG=$T/img; f=0
        c() { if [ "$2" = "$3" ]; then :; else echo "FAIL: $B: $1: got [$3], want [$2]"; f=1; fi; }
        # FAT, 100 MB + 1000 bytes -> 200 MB: tail padded, then 8 MB chunks only
        echo vfat > $T/fstype; echo 4000 > $T/kfree; rm -f $T/dd.log
        head -c $((100 * 1048576 + 1000)) /dev/zero > $SYSTEM_IMG
        vd_img_extend 200; c "fat extend rc" 0 $?
        c "fat size" $((200 * 1048576)) "$(wc -c < $SYSTEM_IMG | tr -d ' ')"
        big=$(tail -n +3 $T/dd.log | awk '$1 > 8' | head -1)   # the first two are the 4 KB / 1 byte tail pad
        c "no dd chunk over 8 MB" "" "$big"
        c "chunks" "255 3096 8 8 8 8 8 8 8 8 8 8 8 8 3" "$(tr '\n' ' ' < $T/dd.log | sed 's/ $//')"
        # FAT, not enough Kindle space -> stops, rc 1
        echo 100 > $T/kfree; head -c $((100 * 1048576)) /dev/zero > $SYSTEM_IMG; rm -f $T/dd.log
        vd_img_extend 300; c "space stop rc" 1 $?
        c "space stop wrote nothing" "" "$(cat $T/dd.log 2>/dev/null)"
        # vd_sys_grow_locked: extend fails -> file cut back to the old size, state removed
        st=$T/resize.state
        vd_sys_grow_locked 300 /bin/false /dev/null 100 $st; c "grow_locked rc" 1 $?
        c "cut back" $((100 * 1048576)) "$(wc -c < $SYSTEM_IMG | tr -d ' ')"
        c "state removed" no "$([ -f $st ] && echo yes || echo no)"
        # not FAT: sparse truncate, no dd at all
        echo ext4 > $T/fstype; echo 4000 > $T/kfree; rm -f $T/dd.log
        vd_img_extend 400; c "ext4 rc" 0 $?
        c "ext4 size" $((400 * 1048576)) "$(wc -c < $SYSTEM_IMG | tr -d ' ')"
        c "ext4 no dd" "" "$(cat $T/dd.log 2>/dev/null)"
        exit $f
    ) || fail=1
done
for B in cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do   # GitHub #2: both installers
    awk '/^vd_sys_grow_online\(\)/,/^}/' $B | grep -q 'case "$(uname -r)" in 3.\*|4.1.\*) return 1 ;; esac' || { echo "FAIL: $B grows online on 3.0 / 4.1 kernels"; fail=1; }
done
awk '/^sg_extend\(\)/,/^}/' host/legacy/boot/lib/sysgrow.sh | grep -q '\[ $n -le 8 \] || n=8' || { echo "FAIL: legacy sysgrow sg_extend chunks are not 8 MB"; fail=1; }
[ $fail = 0 ] && echo "img-extend-chunk-test OK"
exit $fail
