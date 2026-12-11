// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

final class OoonanaSettingsOrder {
    private static final int[] ORDER={6,7,2,4,5,0,1,3};
    private OoonanaSettingsOrder(){}
    static int originalIndex(int index) { return ORDER[index]; }
}
