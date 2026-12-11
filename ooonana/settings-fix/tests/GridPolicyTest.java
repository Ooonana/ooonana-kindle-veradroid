// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
public final class GridPolicyTest {
    private static int count;
    private static void same(int want,int got) { count++;if(want!=got)throw new AssertionError(want+" != "+got); }
    public static void main(String[] args) {
        for(int width : new int[]{0,280,319,320,450,800}) {
            for(int pick=2;pick<=5;pick++)same(pick,OoonanaGridPolicy.columns(width,pick));
            int auto=width>0&&width<320?3:4;
            for(int invalid : new int[]{-1,0,1,6,99})same(auto,OoonanaGridPolicy.columns(width,invalid));
        }
        same(-1,OoonanaGridPolicy.iconIndex(0)); same(0,OoonanaGridPolicy.iconIndex(1));
        same(1,OoonanaGridPolicy.iconIndex(2)); same(0,OoonanaGridPolicy.badgeIndex(2));
        same(-1,OoonanaGridPolicy.badgeIndex(1));
        same(122,OoonanaGridPolicy.cellHeight(1)); same(144,OoonanaGridPolicy.cellHeight(1.5f));
        same(166,OoonanaGridPolicy.cellHeight(2));same(122,OoonanaGridPolicy.cellHeight(Float.NaN));
        System.out.println(count+" grid policy checks passed");
    }
}
