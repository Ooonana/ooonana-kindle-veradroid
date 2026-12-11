// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
final class OoonanaCarouselMetrics {
    private OoonanaCarouselMetrics(){}
    static int rail(int w,int max,int min) {
        int proposed=Math.min(max,w/9);
        return proposed>=min?proposed:0;
    }
    static int margin(int w,int rail,int gap) {
        return Math.max(gap,Math.min(w/4,rail+gap*2));
    }
    static int dotFirst(int page,int count,int visible) {
        return Math.max(0,Math.min(page-visible/2,Math.max(0,count-visible)));
    }
}
