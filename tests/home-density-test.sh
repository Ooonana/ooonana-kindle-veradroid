#!/bin/sh
# Home card size / density (Density.java is plain Java, no Android classes): JVM test + static wiring checks.
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
fail=0
if command -v javac >/dev/null 2>&1 && javac -version >/dev/null 2>&1 && java -version >/dev/null 2>&1; then
T=${TMPDIR:-/tmp}/vd-density.$$; mkdir -p $T/com/veradroid/home $T/out
cp $S/Density.java $T/com/veradroid/home/
cat > $T/com/veradroid/home/DensityTest.java <<'JEOF'
package com.veradroid.home;
public class DensityTest {
    static int fails;
    static void eq(String n, int a, int b) { if (a != b) { System.out.println("FAIL " + n + ": " + a + " != " + b); fails++; } }
    static void ok(String n, boolean c) { if (!c) { System.out.println("FAIL " + n); fails++; } }
    /** card heights in dp, same arithmetic as BlocksHome (font scale 0.85 = "小", 1.3 line factor, 3 dp shade) */
    static int clock(int d)  { return 2 * Density.cardPadDp(d) + 3 + (Density.hideCaps(d) ? 0 : 13) + Math.round(Density.clockSp(d) * 0.85f * 1.3f) + 20; }
    static int poem(int d)   { return 2 * Density.cardPadDp(d) + 3 + (Density.hideCaps(d) ? 0 : 13) + 2 * Math.round(Density.poemSp(d) * 0.85f * (d == 0 ? 1.15f : 1.3f) * 1.3f) + 2 * Density.poemPadDp(d) + 18; }
    static int quick(int d)  { return 2 * Density.cardPadDp(d) + 3 + (Density.hideCaps(d) ? 0 : 13) + 22 + Density.quickTopDp(d) + Density.quickIconDp(d) + 18; }
    static int calendar(int d) { return 2 * Density.cardPadDp(d) + 3 + 22 + 6 * 24 + 18; }
    static int stats(int d) { return Density.pick(d, 52, 66, 76); }
    public static void main(String[] x) {
        // standard = the sizes before 1.84 (nothing moves for people who do not touch the setting)
        eq("std pad", Density.cardPadDp(1), 12); eq("std gap", Density.gapDp(1), 10); eq("std clock", Density.clockSp(1), 52);
        eq("std poem", Density.poemSp(1), 17); eq("std poem pad", Density.poemPadDp(1), 4); eq("std icon", Density.quickIconDp(1), 52);
        eq("std quick top", Density.quickTopDp(1), 6); eq("std continue pad", Density.continuePadDp(1), 10);
        eq("std cover", Density.coverMaxDp(1), 130); eq("std recent div", Density.recentCoverDiv(1), 4);
        ok("std keeps caps", !Density.hideCaps(1)); ok("loose keeps caps", !Density.hideCaps(2)); ok("compact drops caps", Density.hideCaps(0));
        // clamp: a broken / old value falls back
        eq("clamp -1", Density.clamp(-1), 1); eq("clamp 9", Density.clamp(9), 2); eq("clamp 0", Density.clamp(0), 0); eq("clamp 2", Density.clamp(2), 2);
        eq("pick bad", Density.pick(77, 1, 2, 3), 3);
        // monotonic: compact <= standard <= loose for every size
        for (int d = 0; d < 2; d++) {
            ok("pad mono " + d, Density.cardPadDp(d) <= Density.cardPadDp(d + 1)); ok("gap mono " + d, Density.gapDp(d) <= Density.gapDp(d + 1));
            ok("clock mono " + d, Density.clockSp(d) <= Density.clockSp(d + 1)); ok("icon mono " + d, Density.quickIconDp(d) <= Density.quickIconDp(d + 1));
            ok("height mono " + d, clock(d) <= clock(d + 1) && poem(d) <= poem(d + 1) && quick(d) <= quick(d + 1));
        }
        ok("labels", Density.LABELS.length == 3 && Density.HINTS.length == 3);
        // one first page on a 6" panel (1272x1696 @300dpi = 678x905 dp; top head ~85 dp + bottom tabs ~ 75 dp + pager 40 dp): body ~ 700 dp
        int page = 700;
        int[] c = { clock(0), poem(0), quick(0), calendar(0), stats(0), clock(0) };
        int[] s = { clock(1), poem(1), quick(1), calendar(1), stats(1), clock(1) };
        int[] l = { clock(2), poem(2), quick(2), calendar(2), stats(2), clock(2) };
        int nc = Density.fit(page, Density.gapDp(0), c), ns = Density.fit(page, Density.gapDp(1), s), nl = Density.fit(page, Density.gapDp(2), l);
        System.out.println("fit on a 700 dp page: compact=" + nc + " standard=" + ns + " loose=" + nl);
        ok("compact fits at least 5 cards", nc >= 5);
        ok("compact fits more than standard", nc > ns);
        ok("standard >= loose", ns >= nl);
        // the old 1.82/1.83 layout: a 38 dp band above every card
        int[] b = new int[s.length]; for (int i = 0; i < s.length; i++) b[i] = s[i] + 38;
        System.out.println("1.83 with the band: " + Density.fit(page, Density.gapDp(1), b));
        ok("without the band standard fits more than the 1.83 layout", ns > Density.fit(page, Density.gapDp(1), b));
        eq("fit empty", Density.fit(100, 5, new int[0]), 0);
        eq("fit none", Density.fit(10, 5, new int[] { 50 }), 0);
        eq("fit gap counted", Density.fit(100, 20, new int[] { 40, 40, 40 }), 2);
        if (fails == 0) System.out.println("density: ok");
        System.exit(fails == 0 ? 0 : 1);
    }
}
JEOF
javac -d $T/out $T/com/veradroid/home/Density.java $T/com/veradroid/home/DensityTest.java || { rm -rf $T; exit 1; }
java -cp $T/out com.veradroid.home.DensityTest; rc=$?
rm -rf $T
fail=$rc
else echo "home-density: no working JDK here, JVM part skipped (run it where a full JDK is installed)"; fi
# static wiring: every card builder reads the size, the setting key is one name everywhere
need() { grep -qE "$2" "$1" || { echo "FAIL $(basename "$1"): $3"; fail=1; }; }
need $S/Blocks.java 'DENSITY_KEY = "ui_density"' 'key'
need $S/Blocks.java 'Density\.cardPadDp\(density\(c\)\)' 'Blocks.card() ignores the size'
for f in clockSp poemSp quickIconDp continuePadDp coverMaxDp recentCoverDiv; do need $S/BlocksHome.java "Density\\.$f" "$f not used by the home cards"; done
[ $fail = 0 ] && echo "home-density: ok"
exit $fail
