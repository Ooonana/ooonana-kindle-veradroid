#!/bin/sh
# fix/input-display-1126: when ctl/cmd has no reader, VeraHome (HostLink.undelivered) leaves the user's exit / restart / stop /
# diag as an empty file in its own $X/home; the watchdog turns it into the ctl request it already handles. Symlinks ignored.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/watchdog.sh
    loop=$(awk '/^        for hr_f in diag stop restart exit; do$/,/^        done$/' $f)
    [ -n "$loop" ] || fail "$h: no fallback loop"
    a=$(grep -n 'for hr_f in diag stop restart exit' $f | cut -d: -f1); b=$(grep -n '\[ -f \$X/ctl/exit \] && { rm -f \$X/ctl/exit; do_exit; }' $f | cut -d: -f1)
    [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || fail "$h: fallback loop must run before the ctl checks"
    rm -rf $T/*; mkdir -p $T/home $T/ctl; : > $T/home/exit; : > $T/home/diag; ln -s /etc/passwd $T/home/stop
    X=$T sh -c "t() { echo \"\$*\" >> $T/log; }; $loop"
    [ -f $T/ctl/exit ] && [ -f $T/ctl/diag ] && [ ! -e $T/home/exit ] && [ ! -e $T/home/diag ] || fail "$h: requests not moved"
    [ ! -e $T/ctl/stop ] && [ -L $T/home/stop ] || fail "$h: symlink taken"
    grep -q "desktop request 'exit'" $T/log || fail "$h: not logged"
done
grep -q 'new File(KFB + "home")' android/packages/VeraHome/src/com/veradroid/home/HostLink.java || fail "HostLink does not write the fallback into home/"
echo "HOME REQUEST FALLBACK OK"
