// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

/** E Ink surfaces: no blur, animated repaint, or replacement view trees. */
final class OoonanaInkTheme {
    static final int LINE=0xff70716d, PAPER=0xfff3f3ef, INK=0xff20211f;
    private static final class Scratch {
        final RectF rect=new RectF();
        final Path clip=new Path();
    }
    private static final ThreadLocal<Scratch> scratch=new ThreadLocal<Scratch>() {
        @Override protected Scratch initialValue(){return new Scratch();}
    };
    private OoonanaInkTheme() {}
    private static float dp(Context c,float value){return value*c.getResources().getDisplayMetrics().density;}

    static void drawFrame(Canvas c,Paint p,int l,int t,int r,int b,int stroke,int space,int inner,boolean filled) {
        int w=r-l,h=b-t;
        if (w<=0||h<=0) return;
        float radius=OoonanaInkGeometry.radius(w,h,stroke,space>0||inner>0);
        Scratch temp=scratch.get();
        RectF box=temp.rect;
        box.set(l,t,r,b);
        p.setAntiAlias(true);
        p.setStyle(Paint.Style.FILL);
        p.setColor(filled?Color.BLACK:(space>0&&inner==0?PAPER:Color.WHITE));
        if(!filled && Blocks.veil<16){
            Path clip=temp.clip;
            clip.rewind();clip.addRoundRect(box,radius,radius,Path.Direction.CW);
            int saved=c.save();
            try {c.clipPath(clip);Blocks.fillWhite(c,l,t,r,b,p);} finally {c.restoreToCount(saved);}
        }else{
            c.drawRoundRect(box,radius,radius,p);
        }
        if(!filled){
            float width=OoonanaInkGeometry.border(stroke);
            box.inset(width/2f,width/2f);
            p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(width);p.setColor(LINE);
            c.drawRoundRect(box,Math.max(0f,radius-width/2f),Math.max(0f,radius-width/2f),p);
            p.setStyle(Paint.Style.FILL);
        }
    }
    static void drawCut(Canvas c,Paint p,int left,int right,int y,int stroke,boolean top) {
        float width=OoonanaInkGeometry.border(stroke);
        if(right<=left)return;
        p.setShader(null);p.setStyle(Paint.Style.FILL);p.setColor(LINE);
        c.drawRect(left,top?y:y-width,right,top?y+width:y,p);
    }
    private static GradientDrawable paper(Context ctx,int fill,int edge,float radius) {
        GradientDrawable bg=new GradientDrawable(); bg.setColor(fill);bg.setCornerRadius(dp(ctx,radius));
        if(edge!=0)bg.setStroke(Math.max(1,Math.round(dp(ctx,.8f))),edge);
        return bg;
    }
    static void softenBox(GradientDrawable bg,Context c,int stroke,boolean filled) {
        bg.setCornerRadius(dp(c,7));
        if(!filled && stroke>0)bg.setStroke(Math.max(1,Math.round(OoonanaInkGeometry.border(stroke))),LINE);
    }
    static void header(View v,int ignored) {
        v.setBackground(paper(v.getContext(),INK,0,6));
    }
    static void appIcon(View v) {
        v.setBackground(paper(v.getContext(),PAPER,0xffb6b6b1,9));
        int p=Math.round(dp(v.getContext(),5)); v.setPadding(p,p,p,p);
    }
    static void quickMode(TextView v) {v.setGravity(Gravity.START|Gravity.CENTER_VERTICAL);}
    static void recentCard(LinearLayout v) {
        if(v.getLayoutParams() instanceof LinearLayout.LayoutParams){
            LinearLayout.LayoutParams lp=(LinearLayout.LayoutParams)v.getLayoutParams();
            int gap=Math.round(dp(v.getContext(),20));
            lp.leftMargin=gap;lp.rightMargin=gap;
            v.setLayoutParams(lp);
        }
        v.setBackground(paper(v.getContext(),PAPER,INK,11));
    }
    static void navBase(LinearLayout row,int ignored) {
        GradientDrawable bg=paper(row.getContext(),PAPER,0,0);
        row.setBackground(bg);
    }
    static void readingTitle(TextView t){
        t.setTypeface(Typeface.SERIF,Typeface.BOLD);
    }
}
