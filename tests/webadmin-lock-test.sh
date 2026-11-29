#!/bin/sh
# Transfer / admin web page vs. the lock screen (VeraHome Transfer.java), device audit 2026-11-26: the web PIN let a browser
# take screenshots, list / delete files, open SSH ... while the Kindle-side lock screen was up. Now, while LockScreen.locked(),
# route() answers only GET /api/state and refuses everything else (uploads included) with 423 before any handler runs.
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
T=$S/Transfer.java
fail=0
grep -q 'static boolean locked(Context c) { return enabled(c) && (showing() || !isUnlocked(c)); }' $S/LockScreen.java \
    || { echo "FAIL LockScreen.java: no locked()"; fail=1; }
# order inside route(): authed check < lock gate < admin.handle < upload / delete handlers
awk '
    /private void route\(Req r, InputStream in, OutputStream out\)/ { inr = 1 }
    inr && /if \(!authed\(r\)\)/ && !a { a = NR }
    inr && /if \(LockScreen\.locked\(ctx\) && !\(r\.method\.equals\("GET"\) && r\.path\.equals\("\/api\/state"\)\)\)/ && !g { g = NR }
    inr && /json\(out, 423, obj\("ok", false, "locked", true/ && !j { j = NR }
    inr && /admin\.handle\(r, in, out\)/ && !h { h = NR }
    inr && /r\.path\.equals\("\/api\/upload"\)/ && !u { u = NR }
    inr && /r\.path\.equals\("\/api\/delete"\)/ && !d { d = NR }
    END { if (!(a && g && j && h && u && d && a < g && g < j && j < h && h < u && h < d)) { printf "order a=%d gate=%d 423=%d admin=%d upload=%d delete=%d\n", a, g, j, h, u, d; exit 1 } }
' $T || { echo "FAIL Transfer.java: the lock gate must sit after the login check and before every handler"; fail=1; }
grep -q '"locked", LockScreen.locked(ctx)' $T || { echo "FAIL Transfer.java: /api/state does not report locked"; fail=1; }
grep -q 'if(r.status==423&&j.locked)lockedToast(j.msg);' android/packages/VeraHome/assets/web.html || { echo "FAIL web.html: 423 not shown"; fail=1; }
[ $fail = 0 ] && echo "webadmin-lock-test OK"
exit $fail
