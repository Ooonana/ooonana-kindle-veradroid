// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
public final class SettingsOrderTest {
    public static void main(String[] args) {
        int[] expected = {6,7,2,4,5,0,1,3};
        boolean[] seen = new boolean[8];
        for(int i=0;i<8;i++) {
            int id=OoonanaSettingsOrder.originalIndex(i);
            if(id!=expected[i] || seen[id]) throw new AssertionError();
            seen[id]=true;
        }
        System.out.println("All eight original My Kindle sections kept; settings categories first.");
    }
}
