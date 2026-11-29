#!/bin/sh
# Transfer (wireless file transfer web page) PIN brute force, hunt 2026-11-26. The old check locked for a flat 60 s after
# every 5 wrong PINs (about 17 h to try all 10000 PINs) and kept the PIN for the whole session. Now PinGuard: one server-wide
# counter (reconnecting, new cookies or new IPs gain nothing), wait doubles up to 6 h, and after 20 wrong PINs the PIN is
# replaced. JVM part needs a JDK; the static part always runs.
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
fail=0
need()   { grep -qE "$2" "$1" || { echo "FAIL $(basename "$1"): $3"; fail=1; }; }
forbid() { grep -qE "$2" "$1" && { echo "FAIL $(basename "$1"): $3"; fail=1; } || true; }
[ -f $S/PinGuard.java ] || { echo "FAIL PinGuard.java missing"; fail=1; }
need   $S/Transfer.java 'new PinGuard\(' 'Transfer uses PinGuard'
need   $S/Transfer.java 'guard\.check\(given, System\.currentTimeMillis\(\)\)' 'checkPin goes through the guard'
forbid $S/Transfer.java 'lockedUntil = System\.currentTimeMillis\(\) \+ 60000' 'old flat 60 s lockout'
if command -v javac >/dev/null 2>&1 && javac -version >/dev/null 2>&1 && [ -f $S/PinGuard.java ]; then
    o=$(mktemp -d)
    mkdir -p $o/com/veradroid/home
    cp $S/PinGuard.java $o/com/veradroid/home/
    cat > $o/com/veradroid/home/PinGuardT.java <<'JEOF'
package com.veradroid.home;
public class PinGuardT {
    static int bad;
    static void chk(boolean c, String m) { if (!c) { System.out.println("FAIL " + m); bad = 1; } }
    public static void main(String[] a) {
        long want[] = { 0, 0, 0, 0, 0, 60000, 0, 0, 0, 0, 120000, 0, 0, 0, 0, 240000 };
        for (int f = 0; f < want.length; f++) chk(PinGuard.lockoutMs(f) == want[f], "lockoutMs(" + f + ")");
        chk(PinGuard.lockoutMs(1000000) == 21600000, "lockoutMs cap 6 h");
        java.security.SecureRandom r = new java.security.SecureRandom();
        // 1. five wrong -> locked; a locked server refuses even the right PIN, however many "connections" ask
        PinGuard g = new PinGuard(r); String p = g.reset();
        String wrong = p.equals("0000") ? "1111" : "0000";
        long t = 1000000;
        for (int i = 0; i < 5; i++) chk(g.check(wrong, t) == 1, "wrong " + i);
        for (int i = 0; i < 1000; i++) chk(g.check(p, t + 1000) == 2, "locked refuses the right PIN");
        chk(g.check(p, t + 61000) == 0, "right PIN after the wait");
        // 2. brute force for a whole week at the fastest possible rate: never faster than the lockout, PIN keeps changing,
        //    and the attacker's hit rate stays tiny
        int hits = 0, tries = 0, rotations = 0;
        for (int trial = 0; trial < 200; trial++) {
            PinGuard h = new PinGuard(r); h.reset();
            String last = h.pin(); long now = 0; int guess = 0;
            while (now < 7L * 24 * 3600 * 1000) {
                String gs = String.format("%04d", guess++ % 10000);
                int v = h.check(gs, now); tries++;
                if (v == 0) { hits++; break; }
                if (!h.pin().equals(last)) { rotations++; last = h.pin(); }
                now += v == 2 ? h.waitLeft(now) + 1 : 1;   // wait just long enough, then try again at once
            }
        }
        chk(rotations > 0, "PIN is replaced after repeated wrong tries");
        double perWeek = hits / 200.0;
        System.out.println("attacker, 1 week, max rate: " + tries / 200 + " guesses and " + hits + "/200 hits");
        chk(tries / 200 < 300, "too many guesses per week: " + tries / 200);
        chk(perWeek < 0.08, "hit rate per week too high: " + perWeek);
        // 3. a right PIN resets the wait
        PinGuard k = new PinGuard(r); String kp = k.reset(); String kw = kp.equals("0000") ? "1111" : "0000";
        for (int i = 0; i < 5; i++) k.check(kw, 0);
        chk(k.check(kp, 61000) == 0, "right PIN accepted after wait");
        for (int i = 0; i < 4; i++) chk(k.check(kw, 62000) == 1, "wrong again");
        chk(k.check(kw, 62000) == 1 && k.waitLeft(62000) == 60000, "wait restarts at 60 s after a success");
        System.exit(bad);
    }
}
JEOF
    javac -encoding UTF-8 -nowarn -d $o $o/com/veradroid/home/*.java 2>&1 | grep -v '^Note'
    java -cp $o com.veradroid.home.PinGuardT || fail=1
    rm -rf $o
else
    echo "no JDK or no PinGuard: JVM part skipped"
fi
[ $fail = 0 ] && echo "transfer-pin-lockout-test OK"
exit $fail
