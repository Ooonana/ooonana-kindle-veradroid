// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.ime;

public final class KeyFaceTest {
    public static void main(String[] args) {
        int checks=0;
        for(int width=240;width<=1000;width++) {
            float[] w=new float[7];
            for(int i=0;i<w.length;i++) w[i]=OoonanaKeyMetrics.englishWeight(i);
            int[] e=KeyGrid.edges(width,w);
            if(e[0]!=0 || e[7]!=width)throw new AssertionError();
            for(int i=0;i<7;i++) {
                int n=e[i+1]-e[i]-4;
                float scale=OoonanaKeyMetrics.textScale(n,80,1);
                if(n<12 || scale<=0 || scale>1 || 80*scale>n-3.999)throw new AssertionError();
                if(OoonanaKeyMetrics.iconSize(n,42,1)>n-4)throw new AssertionError();
                checks+=3;
            }
            if(e[3]-e[2] <= 2*(e[1]-e[0]))throw new AssertionError();
            checks++;
        }
        if(!OoonanaKeyMetrics.isBackspace("Del") || OoonanaKeyMetrics.isBackspace("Edit"))throw new AssertionError();
        if (!"Del".equals(OoonanaKeyMetrics.displayLabel("Del")) ||
            !"Sym".equals(OoonanaKeyMetrics.displayLabel("Symbols")) ||
            !"Edit".equals(OoonanaKeyMetrics.displayLabel("Edit"))) throw new AssertionError();
        System.out.println(checks+" width, label-fit and icon-size checks passed");
    }
}
