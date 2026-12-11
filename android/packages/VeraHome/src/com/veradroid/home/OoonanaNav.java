// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

/** Adds the compact Ooonana strip within the existing VeraHome window. */
final class OoonanaNav {
    private static final int MATCH = ViewGroup.LayoutParams.MATCH_PARENT;
    private OoonanaNav() {}

    static void decorate(LinearLayout outer) {
        if (outer.getChildCount() != 1 || !(outer.getChildAt(0) instanceof LinearLayout)) return;
        LinearLayout row = (LinearLayout) outer.getChildAt(0);
        if (row.getChildCount() != 3) return;
        Context c = outer.getContext();
        View back = row.getChildAt(0), home = row.getChildAt(1), recents = row.getChildAt(2);
        int originalHeight = row.getLayoutParams().height;
        View controls = action(c, Icons.Kind.SLIDERS, "Quick controls",
            new Runnable() { public void run() { Panel.open(c); } });
        View refresh = action(c, Icons.Kind.REFRESH, "Refresh screen",
            new Runnable() { public void run() { HostLink.cmd("clear"); } });
        back.setContentDescription("Back");
        home.setContentDescription("Home");
        recents.setContentDescription("Recent apps");
        GestureFrame gestures = new GestureFrame(c, row);
        row.removeAllViews();
        row.setBackgroundColor(0xffefefeb);
        for (View cell : new View[]{controls, recents, home, back, refresh})
            row.addView(cell, new LinearLayout.LayoutParams(0, MATCH, 1));
        outer.removeView(row);
        gestures.attachRow(originalHeight);
        outer.addView(gestures, new LinearLayout.LayoutParams(MATCH, originalHeight));
    }

    private static View action(Context c, Icons.Kind kind, String name, Runnable callback) {
        FrameLayout target = new FrameLayout(c);
        int side = Ui.dp(c, 19);
        target.addView(new Icons.IconView(c, kind), new FrameLayout.LayoutParams(side, side, Gravity.CENTER));
        target.setContentDescription(name);
        Ui.fast(target);
        target.setOnClickListener(v -> {
            if (!LockScreen.showing()) callback.run();
        });
        return target;
    }

    private static final class GestureFrame extends FrameLayout {
        private final LinearLayout row;
        private final FrameLayout handle;
        private final int handleWidth, handleHeight, minimum;
        private boolean hidden, possible, claimed;
        private float downX, downY;

        GestureFrame(Context c, LinearLayout row) {
            super(c);
            this.row = row;
            handleWidth = Ui.dp(c, 72);
            handleHeight = Ui.dp(c, 15);
            minimum = Math.max(1, Ui.dp(c, 9));
            handle = new FrameLayout(c);
            View pill = new View(c);
            GradientDrawable ink = new GradientDrawable();
            ink.setColor(Color.DKGRAY);
            ink.setCornerRadius(Ui.dp(c, 2));
            pill.setBackground(ink);
            handle.addView(pill, new FrameLayout.LayoutParams(Ui.dp(c, 40), Ui.dp(c, 3), Gravity.CENTER));
            handle.setContentDescription("Show navigation");
            handle.setOnClickListener(v -> {
                if (!LockScreen.showing()) setHidden(false);
            });
            handle.setVisibility(GONE);
        }

        void attachRow(int reservedHeight) {
            int rowHeight = Ui.dp(getContext(), 26);
            if (reservedHeight > 0) rowHeight = Math.min(rowHeight, reservedHeight);
            addView(row, new FrameLayout.LayoutParams(MATCH, rowHeight, Gravity.BOTTOM));
            addView(handle, new FrameLayout.LayoutParams(handleWidth, handleHeight, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL));
        }

        private void setHidden(boolean collapse) {
            hidden = collapse;
            row.setVisibility(collapse ? INVISIBLE : VISIBLE);
            handle.setVisibility(collapse ? VISIBLE : GONE);
        }

        private void begin(MotionEvent ev) {
            possible = !LockScreen.showing()
                && (!hidden
                    ? ev.getY() >= row.getTop() && ev.getY() <= row.getBottom()
                    : NavGesture.onHandle(ev.getX(), ev.getY(), getWidth(), getHeight(), handleWidth, handleHeight));
            downX = ev.getRawX();
            downY = ev.getRawY();
            claimed = false;
        }

        private int direction(MotionEvent ev) {
            return NavGesture.direction(hidden, ev.getRawX() - downX, ev.getRawY() - downY, minimum);
        }

        @Override public boolean onInterceptTouchEvent(MotionEvent ev) {
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: begin(ev); break;
                case MotionEvent.ACTION_POINTER_DOWN:
                case MotionEvent.ACTION_CANCEL: possible = claimed = false; break;
                case MotionEvent.ACTION_MOVE:
                    if (possible && !LockScreen.showing() && direction(ev) != NavGesture.NONE) {
                        claimed = true;
                        return true; // Cancel the child press before handling the swipe.
                    }
                    break;
                default: break;
            }
            return false;
        }

        @Override public boolean onTouchEvent(MotionEvent ev) {
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: begin(ev); return possible;
                case MotionEvent.ACTION_POINTER_DOWN:
                case MotionEvent.ACTION_CANCEL: possible = claimed = false; return true;
                case MotionEvent.ACTION_MOVE:
                    if (possible && !LockScreen.showing() && direction(ev) != NavGesture.NONE) claimed = true;
                    return true;
                case MotionEvent.ACTION_UP:
                    if (claimed && !LockScreen.showing() && direction(ev) != NavGesture.NONE) setHidden(!hidden);
                    possible = claimed = false;
                    return true;
                default: return true;
            }
        }
    }
}
