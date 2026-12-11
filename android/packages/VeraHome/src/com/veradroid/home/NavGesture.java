// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

/** Geometry only. Return -1 for an upward swipe, +1 for downward. */
final class NavGesture {
    static final int NONE = 0, UP = -1, DOWN = 1;
    private NavGesture() {}
    static int direction(boolean collapsed, float dx, float dy, float minimum) {
        if (Math.abs(dy) < minimum || Math.abs(dy) < Math.abs(dx) * 1.4f) return NONE;
        return collapsed ? (dy < 0 ? UP : NONE) : (dy > 0 ? DOWN : NONE);
    }
    static boolean onHandle(float x, float y, int w, int h, float width, float height) {
        return w > 0 && h > 0 && Math.abs(x - w / 2f) <= width / 2f && y >= Math.max(0, h - height) && y <= h;
    }
}
