// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
public final class ThemeGeometryTest {
    private static double lum(int value) { double c=value/255d;return c<=.04045?c/12.92:Math.pow((c+.055)/1.055,2.4);}
    public static void main(String[] args){
        int n=0;
        for(int width:new int[]{0,8,20,48,280,320,384,1072}) for(int height:new int[]{0,6,18,32,56,160,850}) for(int stroke=1;stroke<=6;stroke++){
            float small=OoonanaInkGeometry.radius(width,height,stroke,false),large=OoonanaInkGeometry.radius(width,height,stroke,true);
            if(small<0||large<small||large>Math.min(width,height)*.5f)throw new AssertionError("radius");
            if(OoonanaInkGeometry.border(stroke)>stroke)throw new AssertionError("stroke");
            n+=2;
        }
        if ((lum(243)+.05)/(lum(32)+.05)<4.5)throw new AssertionError("text contrast");
        if ((lum(243)+.05)/(lum(113)+.05)<3)throw new AssertionError("outline contrast");
        System.out.println((n+2)+" frame geometry and contrast checks passed");
    }
}
