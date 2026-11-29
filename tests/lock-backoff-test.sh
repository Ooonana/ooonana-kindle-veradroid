#!/bin/sh
# Lock-screen PIN (VeraHome LockScreen.java), device audit 2026-11-26: 30 s after every 5 wrong PINs let a 4-digit PIN be
# brute-forced in about 17 hours. Now: 5 wrong -> 30 s, then doubling per further wrong PIN up to 1 hour, persisted in the
# prefs (fails / until), reset on success. JVM part runs when a JDK is installed.
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
L=$S/LockScreen.java
fail=0
need()   { grep -qE "$2" "$1" || { echo "FAIL $(basename "$1"): $3"; fail=1; }; }
forbid() { grep -qE "$2" "$1" && { echo "FAIL $(basename "$1"): $3"; fail=1; } || true; }
forbid $L 'f % TRIES == 0' 'old flat 30 s every 5 failures'
need   $L 'WAIT_MAX_MS = 3600000' 'cap at 1 hour'
need   $L 'long w = lockoutMs\(f\);' 'check() uses the escalating lockout'
need   $L 'e\.putLong\("until", System\.currentTimeMillis\(\) \+ w\)' 'lockout end persisted'
need   $L 'putInt\("fails", 0\)\.putLong\("until", 0\)' 'reset on success'
need   $L 'Math\.max\(WAIT_MS, lockoutMs\(p\.getInt\("fails", 0\)\)\)' 'clock rolled back: wait at most the current step'
forbid $S/LockSettingsActivity.java '\(\(w \+ 999\) / 1000\) \+ " 秒后再试"' 'settings shows minutes for long waits too'
if command -v javac >/dev/null 2>&1 && javac -version >/dev/null 2>&1; then
    o=$(mktemp -d)
    {
        echo 'public class LockBackoffT {'
        grep -E 'static final int MIN = 4, MAX = 6;|private static final int TRIES = 5;|private static final long WAIT_MS = ' $L
        awk '/static long lockoutMs\(int f\) \{/ { p = 1 } p { print } p && /^    }$/ { exit }' $L
        awk '/static String waitText\(long ms\) \{/ { p = 1 } p { print } p && /^    }$/ { exit }' $L
        cat <<'EOF'
    public static void main(String[] a) {
        long[] want = { 0, 0, 0, 0, 0, 30000, 60000, 120000, 240000, 480000, 960000, 1920000, 3600000, 3600000, 3600000 };
        int bad = 0;
        for (int f = 0; f < want.length; f++) if (lockoutMs(f) != want[f]) { System.out.println("FAIL lockoutMs(" + f + ") = " + lockoutMs(f) + ", want " + want[f]); bad = 1; }
        if (lockoutMs(1000000) != 3600000) { System.out.println("FAIL lockoutMs(huge)"); bad = 1; }
        // brute force of a 4-digit PIN: 10000 tries must take far longer than the old ~17 h
        long t = 0; for (int f = 1; f <= 10000; f++) t += lockoutMs(f);
        if (t < 365L * 24 * 3600 * 1000) { System.out.println("FAIL 10000 tries take only " + t / 3600000 + " h"); bad = 1; }
        if (!"30 秒".equals(waitText(30000)) || !"4 分钟".equals(waitText(240000)) || !"1 小时".equals(waitText(3600000))) { System.out.println("FAIL waitText"); bad = 1; }
        System.exit(bad);
    }
}
EOF
    } > $o/LockBackoffT.java
    if javac -encoding UTF-8 -nowarn -d $o $o/LockBackoffT.java 2>&1 | grep -v '^Note'; then :; fi
    java -cp $o LockBackoffT || fail=1
    rm -rf $o
else
    echo "no JDK here: JVM part skipped"
fi
[ $fail = 0 ] && echo "lock-backoff-test OK"
exit $fail
