#!/bin/sh
# AppProf.migrate (hunt 2026-11-26): the old version sent every appdisp_<pkg> pref to the host with an asynchronous command and
# deleted the pref at once, so settings were lost whenever the command was not delivered or the host dropped it (HostService
# runs it at boot, before the host's command listener may be up), and it overwrote a newer host setting with the old one. Now
# AppProfMigration deletes a pref only after the host's table shows a user entry for the package. JVM part needs a JDK.
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
fail=0
need()   { grep -qE "$2" "$1" || { echo "FAIL $(basename "$1"): $3"; fail=1; }; }
forbid() { grep -qE "$2" "$1" && { echo "FAIL $(basename "$1"): $3"; fail=1; } || true; }
[ -f $S/AppProfMigration.java ] || { echo "FAIL AppProfMigration.java missing"; fail=1; }
need   $S/AppProf.java 'AppProfMigration\.run\(old' 'migrate goes through the confirmed migration'
need   $S/AppProf.java 'HostLink\.cmdSync\("appset ' 'delivery is checked'
forbid $S/AppProf.java 'save\(k\.substring\(8\), spec\)' 'old fire-and-forget save + remove'
if command -v javac >/dev/null 2>&1 && javac -version >/dev/null 2>&1 && [ -f $S/AppProfMigration.java ]; then
    o=$(mktemp -d); mkdir -p $o/com/veradroid/home; cp $S/AppProfMigration.java $o/com/veradroid/home/
    cat > $o/com/veradroid/home/AppProfMigrationT.java <<'JEOF'
package com.veradroid.home;
import java.util.*;
public class AppProfMigrationT {
    static int bad;
    static void chk(boolean c, String m) { if (!c) { System.out.println("FAIL " + m); bad = 1; } }
    /** a host that applies a sent line after `delay` polls (-1 = never), or refuses delivery */
    static class H implements AppProfMigration.Host {
        Map<String, String[]> t = new LinkedHashMap<String, String[]>();
        boolean deliver = true; int delay = 0, sent; Map<String, Integer> pend = new HashMap<String, Integer>();
        Map<String, String> pendSpec = new HashMap<String, String>();
        public Map<String, String[]> table() {
            for (Iterator<Map.Entry<String, Integer>> it = pend.entrySet().iterator(); it.hasNext();) {
                Map.Entry<String, Integer> e = it.next();
                if (e.getValue() == 0) { t.put(e.getKey(), new String[] { "u", pendSpec.get(e.getKey()) }); it.remove(); } else e.setValue(e.getValue() - 1);
            }
            return t;
        }
        public boolean send(String p, String s) { sent++; if (!deliver) return false; if (delay >= 0) { pend.put(p, delay); pendSpec.put(p, s); } return true; }
        public void sleep(long ms) { }
    }
    static Map<String, String> old(String... kv) { Map<String, String> m = new LinkedHashMap<String, String>(); for (int i = 0; i < kv.length; i += 2) m.put(kv[i], kv[i + 1]); return m; }
    public static void main(String[] a) {
        // 1. normal: moved, confirmed, removable
        H h = new H(); h.t.put("com.builtin.app", new String[] { "b", "KFB_FLASH=6" });
        List<String> safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1", "com.b", "KFB_SMOOTH=2"), h);
        chk(safe.size() == 2 && h.sent == 2, "normal run migrates both: " + safe);
        // 2. command not delivered (host listener down): nothing may be deleted
        h = new H(); h.t.put("x", new String[] { "b", "-" }); h.deliver = false;
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(safe.isEmpty(), "undelivered must keep the setting: " + safe);
        // 3. delivered but the host never shows it (dropped line): keep
        h = new H(); h.t.put("x", new String[] { "b", "-" }); h.delay = -1;
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(safe.isEmpty(), "unconfirmed must keep the setting: " + safe);
        // 4. slow host (shows it after 3 polls): still confirmed
        h = new H(); h.t.put("x", new String[] { "b", "-" }); h.delay = 3;
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(safe.size() == 1, "slow host confirmed: " + safe);
        // 5. host table not published at all: nothing sent, nothing deleted
        h = new H();
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(safe.isEmpty() && h.sent == 0, "empty table: keep and do not send blind");
        // 6. host already has a newer user setting: never overwritten, old copy removable
        h = new H(); h.t.put("com.a", new String[] { "u", "KFB_FLASH=9" });
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(safe.size() == 1 && h.sent == 0 && h.t.get("com.a")[1].equals("KFB_FLASH=9"), "newer host setting kept");
        // 7. builtin-only host entry ("b") does not count as migrated
        h = new H(); h.t.put("com.a", new String[] { "b", "KFB_FLASH=6" });
        safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(h.sent == 1 && safe.size() == 1 && h.t.get("com.a")[0].equals("u"), "user setting over a builtin one is sent");
        // 8. idempotent: a second run sends nothing
        int before = h.sent; safe = AppProfMigration.run(old("com.a", "KFB_FLASH=1"), h);
        chk(h.sent == before && safe.size() == 1, "second run does nothing");
        // 9. invalid package name is kept, never dropped; empty spec is removable
        h = new H(); h.t.put("x", new String[] { "b", "-" });
        safe = AppProfMigration.run(old("bad pkg;rm", "KFB_FLASH=1", "com.empty", ""), h);
        chk(safe.size() == 1 && safe.get(0).equals("com.empty") && h.sent == 0, "invalid kept, empty dropped: " + safe);
        // 10. one failure does not stop the others
        h = new H(); h.t.put("x", new String[] { "b", "-" });
        safe = AppProfMigration.run(old("bad pkg", "A=1", "com.ok", "KFB_FLASH=1"), h);
        chk(safe.size() == 1 && safe.get(0).equals("com.ok"), "others still migrate: " + safe);
        System.exit(bad);
    }
}
JEOF
    javac -encoding UTF-8 -nowarn -d $o $o/com/veradroid/home/*.java 2>&1 | grep -v '^Note'
    java -cp $o com.veradroid.home.AppProfMigrationT || fail=1
    rm -rf $o
else
    echo "no JDK or no AppProfMigration: JVM part skipped"
fi
[ $fail = 0 ] && echo "appprof-migrate-test OK"
exit $fail
