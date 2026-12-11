// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
final class PagerTest {
    static void eq(int a, int b) { if (a != b) throw new AssertionError(a + " != " + b); }
    public static void main(String[] args) {
        eq(OoonanaRecentsPager.clamp(9,0),0); eq(OoonanaRecentsPager.clamp(9,1),0);
        eq(OoonanaRecentsPager.clamp(-1,4),0); eq(OoonanaRecentsPager.clamp(4,4),3);
        eq(OoonanaRecentsPager.clamp(2,5),2); eq(OoonanaRecentsPager.direction(-45,5,24),1);
        eq(OoonanaRecentsPager.direction(45,5,24),-1); eq(OoonanaRecentsPager.direction(-5,45,24),0);
        eq(OoonanaRecentsPager.direction(-20,1,24),0); eq(OoonanaRecentsPager.direction(-37,33,24),0);
        System.out.println("Discrete recents pager: 10 checks passed");
    }
}
