// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewParent;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;

/** Optional presentation layer. Existing task, close, lock and memory logic stays in SwitcherActivity. */
public final class OoonanaRecentsCarousel extends FrameLayout implements ViewGroup.OnHierarchyChangeListener {
    private final LinearLayout list;
    private final ScrollView scroll;
    private final TextView count;
    private final Button previous, next;
    private final int slop;
    private final ArrayList<View> pages = new ArrayList<View>(13);
    private boolean updatePending, swiping, rejectGesture;
    private View selected;
    private int page;
    private float downX, downY;

    public static void attach(LinearLayout list) {
        ViewParent sp = list.getParent();
        if (!(sp instanceof ScrollView)) return;
        ScrollView scroll = (ScrollView) sp;
        ViewParent rp = scroll.getParent();
        if (!(rp instanceof LinearLayout)) return;
        LinearLayout root = (LinearLayout) rp;
        int at = root.indexOfChild(scroll);
        if (at < 0) return;
        LinearLayout.LayoutParams original = (LinearLayout.LayoutParams) scroll.getLayoutParams();
        OoonanaRecentsCarousel card = new OoonanaRecentsCarousel(list, scroll);
        root.removeView(scroll);
        card.addView(scroll, new FrameLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT));
        root.addView(card, at, original);
        root.addView(card.navigation(), at + 1);
        list.setOnHierarchyChangeListener(card);
        card.refresh();
    }

    private OoonanaRecentsCarousel(LinearLayout list, ScrollView scroll) {
        super(list.getContext());
        this.list = list;
        this.scroll = scroll;
        slop = ViewConfiguration.get(getContext()).getScaledTouchSlop();
        previous = navigationButton("Previous", -1);
        next = navigationButton("Next", 1);
        count = new TextView(getContext());
        count.setTextColor(Color.BLACK);
        count.setTextSize(14);
        count.setGravity(Gravity.CENTER);
        count.setSingleLine(true);
        count.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setFocusable(false);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private GradientDrawable outline(int fill, int stroke) {
        GradientDrawable out = new GradientDrawable();
        out.setColor(fill);
        out.setStroke(dp(1), stroke);
        out.setCornerRadius(dp(8));
        return out;
    }

    private Button navigationButton(String label, final int direction) {
        Button b = new Button(getContext());
        b.setText(label);
        b.setTextSize(14);
        b.setAllCaps(false);
        b.setSingleLine(true);
        b.setEllipsize(TextUtils.TruncateAt.END);
        b.setMinWidth(0);
        b.setMinimumWidth(0);
        b.setPadding(dp(6), 0, dp(6), 0);
        b.setTextColor(new android.content.res.ColorStateList(
            new int[][] {{-android.R.attr.state_enabled}, {}},
            new int[] {0xff626262, Color.BLACK}));
        StateListDrawable fill = new StateListDrawable();
        fill.addState(new int[] {-android.R.attr.state_enabled}, outline(Color.WHITE, 0xffbdbdbd));
        fill.addState(new int[] {android.R.attr.state_pressed}, outline(0xffdddddd, Color.BLACK));
        fill.addState(new int[] {}, outline(Color.WHITE, Color.BLACK));
        b.setBackground(fill);
        b.setStateListAnimator(null);
        b.setSoundEffectsEnabled(false);
        b.setOnClickListener(new OnClickListener() {
            @Override public void onClick(View view) { step(direction); }
        });
        return b;
    }

    private LinearLayout navigation() {
        Context c = getContext();
        LinearLayout bar = new LinearLayout(c);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(0, dp(2), 0, 0);
        bar.addView(previous, new LinearLayout.LayoutParams(0, dp(44), 1.15f));
        bar.addView(count, new LinearLayout.LayoutParams(0, dp(44), .85f));
        bar.addView(next, new LinearLayout.LayoutParams(0, dp(44), 1.15f));
        return bar;
    }

    // Stock item = outer LinearLayout containing the action row and rule.
    // Rearrange existing views, leaving all original click listeners and task IDs intact.
    private void cardify(LinearLayout box) {
        if (box.getChildCount() != 2 || !(box.getChildAt(0) instanceof LinearLayout)) return;
        LinearLayout row = (LinearLayout) box.getChildAt(0);
        if (row.getOrientation() != LinearLayout.HORIZONTAL) return;
        int labelAt = -1;
        for (int i = 0; i < row.getChildCount(); i++) {
            if (row.getChildAt(i) instanceof TextView) { labelAt = i; break; }
        }
        if (labelAt < 0) return;
        TextView label = (TextView) row.getChildAt(labelAt);
        LinearLayout controls = new LinearLayout(getContext());
        controls.setOrientation(LinearLayout.HORIZONTAL);
        controls.setGravity(Gravity.CENTER);
        while (row.getChildCount() > labelAt + 1) {
            View action = row.getChildAt(labelAt + 1);
            ViewGroup.LayoutParams lp = action.getLayoutParams();
            row.removeView(action);
            controls.addView(action, lp);
        }
        row.setOrientation(LinearLayout.VERTICAL);
        row.setGravity(Gravity.CENTER);
        row.setPadding(dp(10), dp(13), dp(10), dp(13));
        row.setMinimumHeight(dp(96));
        for (int i = 0; i < labelAt; i++) {
            View icon = row.getChildAt(i);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(52), dp(52));
            lp.gravity = Gravity.CENTER;
            icon.setLayoutParams(lp);
        }
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT);
        lp.topMargin = labelAt > 0 ? dp(8) : 0;
        label.setLayoutParams(lp);
        label.setPadding(0, 0, 0, 0);
        label.setGravity(Gravity.CENTER);
        label.setMaxLines(2);
        label.setEllipsize(TextUtils.TruncateAt.END);
        box.getChildAt(1).setVisibility(View.GONE);
        box.setBackground(outline(Color.WHITE, Color.BLACK));
        if (controls.getChildCount() > 0) {
            controls.setPadding(0, 0, 0, dp(8));
            box.addView(controls, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT));
        }
    }

    private void queueRefresh() {
        if (updatePending) return;
        updatePending = true;
        post(new Runnable() {
            @Override public void run() { updatePending = false; refresh(); }
        });
    }

    @Override public void onChildViewAdded(View parent, View child) {
        if (child instanceof LinearLayout) {
            cardify((LinearLayout) child);
            // SwitcherActivity rebuilds all rows synchronously. Avoid displaying
            // an intermediate full column before the one-card refresh.
            child.setVisibility(View.GONE);
        }
        queueRefresh();
    }

    @Override public void onChildViewRemoved(View parent, View child) {
        if (list.getChildCount() == 0) { selected = null; page = 0; }
        queueRefresh();
    }

    private void refresh() {
        pages.clear();
        for (int i = 0; i < list.getChildCount(); i++) {
            View child = list.getChildAt(i);
            if (child instanceof LinearLayout) {
                cardify((LinearLayout) child);
                pages.add(child);
            }
        }
        int wanted = pages.indexOf(selected);
        page = OoonanaRecentsPager.clamp(wanted < 0 ? page : wanted, pages.size());
        showPage();
    }

    private void showPage() {
        selected = pages.isEmpty() ? null : pages.get(page);
        for (View card : pages) {
            int show = card == selected ? View.VISIBLE : View.GONE;
            if (card.getVisibility() != show) card.setVisibility(show);
        }
        previous.setEnabled(page > 0);
        next.setEnabled(page + 1 < pages.size());
        count.setText((pages.isEmpty() ? 0 : page + 1) + " of " + pages.size());
        scroll.scrollTo(0, 0);
    }

    private void step(int delta) {
        if (updatePending) refresh();
        int to = OoonanaRecentsPager.clamp(page + delta, pages.size());
        if (to != page) { page = to; showPage(); }
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent event) {
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = event.getX();
                downY = event.getY();
                rejectGesture = false;
                swiping = false;
                return false;
            case MotionEvent.ACTION_POINTER_DOWN:
            case MotionEvent.ACTION_CANCEL:
                swiping = false;
                rejectGesture = true;
                return false;
            case MotionEvent.ACTION_MOVE:
                float x = event.getX() - downX, y = event.getY() - downY;
                if (Math.abs(y) > slop && Math.abs(y) >= Math.abs(x)) rejectGesture = true;
                if (!rejectGesture && OoonanaRecentsPager.direction(x, y, slop) != 0) {
                    swiping = true;
                    return true;
                }
                return false;
            default:
                return false;
        }
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        if (!swiping) return false;
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_UP:
                if (!rejectGesture) step(OoonanaRecentsPager.direction(
                    event.getX() - downX, event.getY() - downY, Math.max(dp(24), 2 * slop)));
                swiping = false;
                break;
            case MotionEvent.ACTION_POINTER_DOWN:
                rejectGesture = true;
                break;
            case MotionEvent.ACTION_CANCEL:
                swiping = false;
                rejectGesture = true;
                break;
            default:
                break;
        }
        return true;
    }
}
