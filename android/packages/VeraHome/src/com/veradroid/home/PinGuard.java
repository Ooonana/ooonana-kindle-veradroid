package com.veradroid.home;

import java.security.SecureRandom;

/**
 * PIN check for the wireless-transfer web page, with a lockout that does not depend on who is asking: one counter for the
 * whole server, so opening new connections, new sessions or new IPs gains nothing. 5 wrong PINs -> 60 s, then the wait
 * doubles with every further 5 wrong PINs (up to 6 hours). After ROTATE_AFTER wrong PINs against one PIN the PIN itself is
 * replaced by a fresh random one (shown on the Kindle screen), so everything an attacker has tried so far is worthless.
 * No Android classes here, so it can be tested on any JVM.
 */
final class PinGuard {
    static final int TRIES = 5;
    static final int ROTATE_AFTER = 20;
    static final long WAIT_MS = 60000, WAIT_MAX_MS = 21600000;

    /** Wait after the f-th wrong PIN (f = wrong PINs in a row); 0 unless f is a multiple of TRIES. */
    static long lockoutMs(int f) {
        if (f <= 0 || f % TRIES != 0) return 0;
        long w = WAIT_MS;
        for (int i = f / TRIES; i > 1 && w < WAIT_MAX_MS; i--) w *= 2;
        return Math.min(w, WAIT_MAX_MS);
    }

    private final SecureRandom rnd;
    private String pin = "";
    private int streak;   // wrong PINs since the last right one: drives the wait, survives PIN rotation
    private int total;    // wrong PINs against the current PIN: drives rotation
    private long lockedUntil;

    PinGuard(SecureRandom rnd) { this.rnd = rnd; }

    /** New PIN (also what start() uses); clears the lockout. */
    synchronized String reset() {
        newPin();
        streak = 0; lockedUntil = 0;
        return pin;
    }

    private void newPin() {
        String old = pin;
        do { pin = String.format(java.util.Locale.US, "%04d", rnd.nextInt(10000)); } while (pin.equals(old));
        total = 0;
    }

    synchronized String pin() { return pin; }

    /** 0 = PIN right, 1 = wrong, 2 = locked out. Lock check, count and compare happen under one lock. */
    synchronized int check(String given, long now) {
        if (given == null) given = "";
        if (now < lockedUntil) return 2;
        if (pin.length() == 4 && constEq(given, pin)) { streak = 0; return 0; }
        total++; streak++;
        long w = lockoutMs(streak);
        if (w > 0) lockedUntil = now + w;
        if (total >= ROTATE_AFTER) newPin();   // the lockout set above stays
        return 1;
    }

    /** Milliseconds of lockout left. */
    synchronized long waitLeft(long now) { return Math.max(0, lockedUntil - now); }

    static boolean constEq(String a, String b) {
        if (a.length() != b.length()) return false;
        int d = 0;
        for (int i = 0; i < a.length(); i++) d |= a.charAt(i) ^ b.charAt(i);
        return d == 0;
    }
}
