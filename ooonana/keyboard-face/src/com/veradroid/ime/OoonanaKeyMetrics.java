// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.ime;

final class OoonanaKeyMetrics {
    private OoonanaKeyMetrics() {}
    static boolean isBackspace(String label) { return "Del".equals(label); }
    static String displayLabel(String label) {
        if (isBackspace(label)) return "Del";
        return "Symbols".equals(label) ? "Sym" : label;
    }
    static float textScale(float width,float natural,float density) {
        if (natural<=0 || width<=0) return 1f;
        return Math.min(1f,Math.max(.10f,width-4f*density)/natural);
    }
    static float iconSize(float width,float height,float density) {
        return Math.max(0f,Math.min(22f*density,Math.min(width,height)-4f*density));
    }
    static float weight(int i) {
        switch(i) {
            case 1: case 3: return .75f;
            case 2: return 2.55f;
            case 6: return 1.4f;
            default: return 1.05f;
        }
    }
    // 123, comma, Space, period, Sym, Edit, Done
    static float englishWeight(int i) {
        switch (i) {
            case 1: case 3: return .70f;
            case 2: return 3.20f;
            case 4: return 1.25f;
            case 5: return 1.10f;
            case 6: return 1.55f;
            default: return 1.15f;
        }
    }
}
