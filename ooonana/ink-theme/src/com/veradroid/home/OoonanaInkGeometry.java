// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

final class OoonanaInkGeometry {
    private OoonanaInkGeometry(){}
    static float radius(int w,int h,int stroke,boolean large){
        if (w<=0||h<=0) return 0;
        return Math.max(0f,Math.min(Math.min(w,h)*.28f,Math.max(4f,(large?4.2f:3.1f)*stroke)));
    }
    static float border(int original){return Math.max(1f,original*.55f);}
}
