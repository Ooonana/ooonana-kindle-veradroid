// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
public final class CarouselMetricsTest {
    public static void main(String[] args) {
        int n=0;
        for(int w=200;w<=1400;w++) {
            int rail=OoonanaCarouselMetrics.rail(w,44,28);
            int m=OoonanaCarouselMetrics.margin(w,rail,8);
            if(rail!=0&&(rail<28||rail>44)||m<rail+4&&rail>0||w-2*m<w*.5f)throw new AssertionError();
            n+=3;
        }
        for(int count=1;count<24;count++)for(int page=0;page<count;page++){
            int show=Math.min(9,count),first=OoonanaCarouselMetrics.dotFirst(page,count,show);
            if(first<0||first+show>count||page<first||page>=first+show)throw new AssertionError();
            n+=3;
        }
        System.out.println(n+" card width, peek and page-dot checks passed");
    }
}
