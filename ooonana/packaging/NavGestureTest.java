// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
public final class NavGestureTest {
    public static void main(String[] args) {
        check(NavGesture.direction(false,1,10,9)==1,"shown down");
        check(NavGesture.direction(false,1,-10,9)==0,"shown up");
        check(NavGesture.direction(true,1,-10,9)==-1,"hidden up");
        check(NavGesture.direction(true,1,10,9)==0,"hidden down");
        check(NavGesture.direction(false,16,13,9)==0,"diagonal");
        check(NavGesture.direction(true,0,-8,9)==0,"jitter");
        check(NavGesture.onHandle(100,40,200,46,72,15),"handle hit");
        check(!NavGesture.onHandle(100,30,200,46,72,15),"outside height");
        check(!NavGesture.onHandle(10,43,200,46,72,15),"outside width");
        check(!NavGesture.onHandle(0,0,0,0,72,15),"zero size");
        System.out.println("10 navbar gesture checks passed");
    }
    private static void check(boolean passes, String what) {if(!passes) throw new AssertionError(what);}
}
