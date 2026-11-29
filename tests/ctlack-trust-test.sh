#!/bin/sh
# ctlack (host/*/boot/lib/cmd.sh), device audit 2026-11-26: the command FIFO is 0666, so any Android app could send
# "ctlack act.lock" and delete the lock request before VeraHome saw it (no lock screen after wake), or swallow lock.reset /
# usb.ask. Those three are now acknowledged only through wa (a request file in VeraHome's private dir, owner-checked by
# webadmin.sh wa_request); FIFO ctlack still clears the harmless ones.
cd "$(dirname "$0")/.." || exit 2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for l in pw6 k49 legacy; do
    c=host/$l/boot/lib/cmd.sh; w=host/$l/boot/lib/webadmin.sh
    awk '/^ctl_ack\(\) \{/ { p = 1 } p { print } p && /^}$/ { exit }' $c > $T/f.sh
    [ -s $T/f.sh ] || { echo "FAIL $l: no ctl_ack in cmd.sh"; fail=1; continue; }
    grep -q '^        ctlack)  ctl_ack "$a" fifo ;;$' $c || { echo "FAIL $l: FIFO ctlack does not go through ctl_ack"; fail=1; }
    grep -q 'ctlack)   type ctl_ack >/dev/null 2>&1 && ctl_ack "$arg" wa ;;' $w || { echo "FAIL $l: no wa ctlack"; fail=1; }
    r=$(
        X=$T/x; mkdir -p $X/ctl; t() { :; }
        . $T/f.sh
        for n in act.lock lock.reset usb.ask act.panel notice.3 app usb.gone; do : > $X/ctl/$n; done
        : > $T/x/secret
        for n in act.lock lock.reset usb.ask act.panel notice.3 app usb.gone ../secret act./../../secret; do ctl_ack "$n" fifo; done
        echo "fifo: $(ls $X/ctl | tr '\n' ' ')$(ls $X | grep -c secret)"
        ctl_ack act.lock wa; ctl_ack lock.reset wa; ctl_ack usb.ask wa
        echo "wa: $(ls $X/ctl | tr '\n' ' ')"
    )
    want="fifo: act.lock lock.reset usb.ask 1
wa: "
    [ "$r" = "$want" ] || { echo "FAIL $l: got [$r] want [$want]"; fail=1; }
done
S=android/packages/VeraHome/src/com/veradroid/home
grep -q 'if (HostReq.fire(appCtx, "ctlack", name)) return;' $S/HostService.java || { echo "FAIL HostService: sensitive ctl files not acknowledged through wa"; fail=1; }
grep -q 'static boolean fire(Context c, String verb, String arg)' $S/HostReq.java || { echo "FAIL HostReq: no fire()"; fail=1; }
[ $fail = 0 ] && echo "ctlack-trust-test OK"
exit $fail
