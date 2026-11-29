package com.veradroid.home;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Moves the per-app display settings an old VeraHome kept in its own prefs (appdisp_<pkg>) to the host (appprof.sh), without
 * ever losing one: a setting is only reported as safe to delete after the host's published table really shows a user entry
 * for that package. A command that was not delivered (host command listener not up yet at boot), a host that has not
 * published its table, or a host that dropped the line all leave the setting where it is for the next start. A setting the
 * host already has a user entry for is never overwritten (the host copy is the newer one) and counts as migrated.
 * Running it again after a success does nothing. No Android classes here, so it can be tested on any JVM.
 */
final class AppProfMigration {
    private AppProfMigration() { }

    interface Host {
        /** The host's merged table (AppProf.table()): package -> {source, spec}. */
        Map<String, String[]> table();
        /** Sends "appset pkg|spec"; false = not delivered. */
        boolean send(String pkg, String spec);
        void sleep(long ms);
    }

    static final int CONFIRM_POLLS = 8;
    static final long CONFIRM_STEP_MS = 400;

    static boolean validPkg(String p) {
        if (p == null || p.length() == 0 || p.length() > 200) return false;
        for (int i = 0; i < p.length(); i++) {
            char c = p.charAt(i);
            if (!(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '.' || c == '_')) return false;
        }
        return true;
    }

    private static boolean hostHasUser(Map<String, String[]> t, String pkg) {
        String[] e = t == null ? null : t.get(pkg);
        return e != null && e[0] != null && e[0].indexOf('u') >= 0;
    }

    /** @param old package -> spec as found in the old prefs. @return the packages whose old entry may now be deleted. */
    static List<String> run(Map<String, String> old, Host h) {
        List<String> safe = new ArrayList<String>();
        if (old.isEmpty()) return safe;
        Map<String, String[]> t = h.table();
        if (t == null || t.isEmpty()) return safe;   // host table not published (yet): try again next start
        for (Map.Entry<String, String> en : old.entrySet()) {
            String pkg = en.getKey(), spec = en.getValue() == null ? "" : en.getValue();
            if (spec.length() == 0) { safe.add(pkg); continue; }              // nothing to carry over
            if (!validPkg(pkg)) continue;                                      // the host would refuse it: keep, never drop
            if (hostHasUser(t, pkg)) { safe.add(pkg); continue; }              // host copy is newer: do not overwrite
            if (!h.send(pkg, spec)) continue;                                  // not delivered: keep
            boolean ok = false;
            for (int i = 0; i < CONFIRM_POLLS && !ok; i++) {
                h.sleep(CONFIRM_STEP_MS);
                ok = hostHasUser(h.table(), pkg);
            }
            if (ok) safe.add(pkg);
        }
        return safe;
    }
}
