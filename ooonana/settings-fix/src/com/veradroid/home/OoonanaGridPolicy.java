// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

final class OoonanaGridPolicy {
    private OoonanaGridPolicy() {}
    static int columns(int widthDp, int preference) {
        if (preference >= 2 && preference <= 5) return preference;
        return widthDp > 0 && widthDp < 320 ? 3 : 4;
    }
    static int cellHeight(float fontScale) {
        float scale = Float.isNaN(fontScale) ? 1f : Math.max(1f, Math.min(3f, fontScale));
        return 78 + (int)Math.ceil(44f * scale);
    }
    static int iconIndex(int titleIndex) {
        return titleIndex > 0 ? titleIndex - 1 : -1;
    }
    static int badgeIndex(int titleIndex) {
        return titleIndex > 1 ? titleIndex - 2 : -1;
    }
}
