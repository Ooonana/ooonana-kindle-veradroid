// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

/** Pure discrete pager math. Positive advance follows a leftward swipe. */
final class OoonanaRecentsPager {
    private OoonanaRecentsPager() {}
    static int clamp(int position, int entries) {
        return Math.max(0, Math.min(position, entries - 1));
    }
    static int direction(float dx, float dy, float threshold) {
        float horizontal = Math.abs(dx);
        if (horizontal < threshold || horizontal < Math.abs(dy) * 1.25f) return 0;
        return dx < 0 ? 1 : -1;
    }
}
