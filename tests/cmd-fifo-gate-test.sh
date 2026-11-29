#!/bin/sh
# hunt 11-26: the command FIFO (ctl/cmd, 0666) must not run root-level verbs for arbitrary apps. install / uninstall / fullupdate /
# uninstallapp / diag-upload / feedback only count with the per-run secret (CMD_TOK) that wa_do (owner-checked VeraHome request) adds;
# VeraHome sends them as wa requests (HostLink.cmd -> HostReq.fire), install with a sha256 the host re-checks on a root-only copy.
cd "$(dirname "$0")/.." || exit 2
fail=0; bad() { echo "FAIL $1"; fail=1; }
S=android/packages/VeraHome/src/com/veradroid/home
for v in pw6 k49 legacy; do
    c=host/$v/boot/lib/cmd.sh; w=host/$v/boot/lib/webadmin.sh
    grep -q 'case "\$c" in install|uninstall|fullupdate|uninstallapp|diag-upload|feedback)' $c || bad "$v cmd.sh: no gate"
    grep -q '\[ \$trusted = 1 \] || {' $c || bad "$v cmd.sh: gate does not refuse"
    grep -q 'CMD_TOK=' $c || bad "$v cmd.sh: no token"
    grep -q 'export CMD_TOK' $c $w && bad "$v: CMD_TOK must not be exported"
    grep -q 'wa_trusted()' $w && grep -q '^    install)  wa_install' $w && grep -q 'uninstall|fullupdate|diag-upload|feedback) wa_trusted' $w || bad "$v webadmin.sh: wa verbs"
    grep -q 'got=\$(wa_sha256 "\$sd/\$iname.\$1.tmp")' $w && grep -q '"\$got" != "\$ish"' $w || bad "$v webadmin.sh: install does not re-hash the root-owned copy"
    grep -q 'chmod 700 \$sd' $w || bad "$v webadmin.sh: stage dir not root-only"
    grep -q '/data/vd-stage/\*' $c || bad "$v cmd.sh: install does not take the stage path"
done
grep -q 'static boolean isSensitive' $S/HostLink.java && grep -q 'HostReq.fireWithId(ctx, "install"' $S/HostLink.java || bad "HostLink does not route sensitive verbs through HostReq"
# behaviour: run the real gate lines against a fake FIFO stream
T=${TMPDIR:-/tmp}/vd-gate.$$; mkdir -p $T
cat > $T/gate.sh <<'G'
t() { echo "LOG $*" >&2; }
CMD_TOK=0123456789abcdef0123456789abcdef
while read -r c a; do
G
sed -n '/^        trusted=0$/,/^        esac$/p' host/pw6/boot/lib/cmd.sh >> $T/gate.sh
cat >> $T/gate.sh <<'G'
    echo "RUN $c|$a"
done
G
out=$(printf 'install /data/local/tmp/evil.apk\nuninstall\nfullupdate\nuninstallapp com.x\ndiag-upload\nfeedback\n0123456789abcdef0123456789abcdef install /data/vd-stage/a.apk\n0123456789abcdef0123456789abcdef uninstall\nstatus\nwrongtoken install /x\n' | sh $T/gate.sh 2>/dev/null)
echo "$out" | grep -q '^RUN install|/data/vd-stage/a.apk$' || bad "trusted install not delivered"
echo "$out" | grep -q '^RUN uninstall|$' || bad "trusted uninstall not delivered"
echo "$out" | grep -q '^RUN status|$' || bad "plain verbs must still pass"
echo "$out" | grep -q '^RUN install|/x$' && bad "wrong token ran install"
echo "$out" | grep -q '^RUN \(install\|uninstall\|fullupdate\|uninstallapp\|diag-upload\|feedback\)|' && [ "$(echo "$out" | grep -c '^RUN \(install\|uninstall\|fullupdate\|uninstallapp\|diag-upload\|feedback\)|')" != 2 ] && bad "wrong number of root verbs ran"
[ "$(echo "$out" | grep -c '^RUN ')" = 4 ] || bad "untrusted root verbs got through: $(echo "$out" | tr '\n' ' ')"
rm -rf $T
[ $fail = 0 ] && echo "cmd-fifo-gate: ok"; exit $fail
