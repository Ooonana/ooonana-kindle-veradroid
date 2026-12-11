// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;
import android.content.Context;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.RelativeSizeSpan;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
final class OoonanaQuickPanel {
    private static final String[] TITLES = {"HD","Balanced","Fast","Ultra-fast"};
    private static final String[] HINTS = {"Sharp text and images","Everyday reading","Scrolling and browsing","Faster motion, more ghosting"};
    private OoonanaQuickPanel() {}
    static void install(LinearLayout box, LinearLayout upstream) {
        if (upstream.getChildCount()!=5) { box.addView(upstream); return; }
        View[] children = new View[5];
        for (int i=0;i<5;i++) {
            children[i]=upstream.getChildAt(i);
            if (!(children[i] instanceof TextView)) { box.addView(upstream); return; }
        }
        upstream.removeAllViews();
        Context c=box.getContext();
        int pad=OoonanaGrid.dp(c,8);
        LinearLayout deck = new LinearLayout(c);
        deck.setOrientation(LinearLayout.VERTICAL);
        deck.setPadding(pad,pad,pad,pad);
        for (int row=0;row<2;row++) {
            LinearLayout line=new LinearLayout(c);
            for (int col=0;col<2;col++) {
                int idx=row*2+col;
                TextView view=(TextView)children[idx];
                String title=TITLES[idx], hint=HINTS[idx];
                SpannableString label=new SpannableString(title+"\n"+hint);
                label.setSpan(new RelativeSizeSpan(.76f),title.length()+1,label.length(),Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
                view.setText(label);
                view.setContentDescription(title+", "+hint);
                view.setMinHeight(OoonanaGrid.dp(c,57));
                view.setPadding(pad,pad,pad,pad);
                LinearLayout.LayoutParams item=new LinearLayout.LayoutParams(0,-1,1f);
                if(col==1)item.leftMargin=pad;
                line.addView(view,item);
            }
            LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);
            lp.bottomMargin=pad;
            deck.addView(line,lp);
        }
        TextView refresh=(TextView)children[4];
        refresh.setText("Full refresh");
        refresh.setContentDescription("Full refresh once");
        deck.addView(refresh,new LinearLayout.LayoutParams(-1,-2));
        box.addView(deck,new LinearLayout.LayoutParams(-1,-2));
    }
}
