// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.content.Context;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Reuses native live rows, focus order, pagination and listeners. */
final class OoonanaSettingsLayout {
    private static final int INK = 0xff20211f, PAPER = 0xfff3f3ef;
    private OoonanaSettingsLayout() {}

    static void overview(LinearLayout content, LinearLayout heading, LinearLayout list,
                         LinearLayout device, LinearLayout mode, LinearLayout compact) {
        if (content.getChildCount()!=8 || content.getChildAt(0)!=device ||
            content.getChildAt(4)!=mode || content.getChildAt(5)!=compact ||
            content.getChildAt(6)!=heading || content.getChildAt(7)!=list) return;
        // Reparent the exact views while this page is still detached, before the pager sees it.
        View[] views = new View[8];
        ViewGroup.LayoutParams[] params = new ViewGroup.LayoutParams[8];
        for (int i=0;i<8;i++) {
            views[i]=content.getChildAt(i);
            params[i]=views[i].getLayoutParams();
        }
        // Only change this content container. Device, status, quick tiles and options
        // retain each native object's identity and callbacks.
        content.removeAllViews();
        for (int i=0;i<8;i++) {
            int source=OoonanaSettingsOrder.originalIndex(i);
            if (source==2) addSection(content, "Quick actions");
            if (source==4) addSection(content, "Preferences");
            if (source==0) addSection(content, "Device & reading");
            content.addView(views[source], params[source]);
        }
    }

    private static int dp(Context c, float n) {
        return Math.round(n*c.getResources().getDisplayMetrics().density);
    }

    private static void addSection(LinearLayout content, String label) {
        Context c=content.getContext();
        TextView t=new TextView(c);
        t.setText(label);
        t.setTypeface(Typeface.DEFAULT,Typeface.BOLD);
        t.setTextColor(INK);
        t.setTextSize(15);
        t.setPadding(dp(c,3),dp(c,6),dp(c,3),dp(c,3));
        t.setTag("grouphead");  // PageScrollView keeps it with its first row.
        content.addView(t,new LinearLayout.LayoutParams(-1,-2));
    }

    /** A quiet, left-aligned section label; rows below still use the native card. */
    static void sectionHeader(View view) {
        if (!(view instanceof TextView || view instanceof LinearLayout)) return;
        Context c=view.getContext();
        GradientDrawable paint=new GradientDrawable();
        paint.setColor(PAPER);
        paint.setCornerRadius(dp(c,7));
        view.setBackground(paint);
        if(view instanceof LinearLayout){
            LinearLayout row=(LinearLayout)view;
            row.setGravity(Gravity.START|Gravity.CENTER_VERTICAL);
            for(int i=0;i<row.getChildCount();i++){
                View item=row.getChildAt(i);
                if(item instanceof Icons.IconView) ((Icons.IconView)item).setInverted(false);
                else if(item instanceof TextView) ink((TextView)item);
            }
        }else ink((TextView)view);
        view.setPadding(dp(c,11),dp(c,7),dp(c,10),dp(c,7));
    }

    private static void ink(TextView v) {
        v.setGravity(Gravity.START|Gravity.CENTER_VERTICAL);
        v.setTextColor(INK);
        v.setTypeface(Typeface.DEFAULT,Typeface.BOLD);
    }
}
