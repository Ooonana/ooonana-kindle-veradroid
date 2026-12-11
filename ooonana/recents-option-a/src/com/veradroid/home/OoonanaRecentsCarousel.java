// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.app.Activity;
import android.content.Context;
import android.graphics.Color;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.drawable.Drawable;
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
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.IdentityHashMap;

/** Optional presentation layer. Existing task, close, lock and memory logic stays in SwitcherActivity. */
public final class OoonanaRecentsCarousel extends FrameLayout implements ViewGroup.OnHierarchyChangeListener {
    private final LinearLayout list;
    private final ScrollView scroll;
    private final TextView count, hint;
    private final Button previous, next;
    private final int slop;
    private final Rail left, right;
    private final Dots dots;
    private final IdentityHashMap<View, Item> items = new IdentityHashMap<>();
    private int stageWidth = -1, stageHeight = -1;
    private boolean railsFit;
    private static final int PAPER = 0xfff3f3ef, INK = 0xff20211f;
    private static final class Item {
        final TextView title, eyebrow;
        final Drawable icon;
        Item(TextView title, TextView eyebrow, Drawable icon) {
            this.title=title;this.eyebrow=eyebrow;this.icon=icon;
        }
    }
    private final ArrayList<View> pages = new ArrayList<View>(13);
    private boolean updatePending, swiping, rejectGesture;
    private View selected;
    private int page;
    private float downX, downY;

    public static void attach(LinearLayout list, boolean fullScreen) {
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
        if (fullScreen) {
            original.height=0;
            original.weight=1f;
            if(root.getChildCount()>0 && root.getChildAt(0) instanceof LinearLayout && list.getContext() instanceof Activity) {
                LinearLayout header=(LinearLayout)root.getChildAt(0);
                View space=new View(list.getContext());
                header.addView(space,new LinearLayout.LayoutParams(0,1,1f));
                Button back=new Button(list.getContext());
                back.setText("Back");back.setAllCaps(false);back.setTextSize(13);
                back.setMinWidth(0);back.setMinimumWidth(0);back.setMinHeight(0);back.setMinimumHeight(0);
                back.setPadding(card.dp(10),0,card.dp(10),0);
                back.setBackground(card.outline(Color.WHITE,INK));
                back.setStateListAnimator(null);
                back.setOnClickListener(v->((Activity)list.getContext()).onBackPressed());
                header.addView(back,new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT,card.dp(36)));
            }
        }
        card.addView(scroll, new FrameLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER_VERTICAL));
        card.addView(card.left, new FrameLayout.LayoutParams(0, 0, Gravity.LEFT|Gravity.CENTER_VERTICAL));
        card.addView(card.right, new FrameLayout.LayoutParams(0, 0, Gravity.RIGHT|Gravity.CENTER_VERTICAL));
        root.addView(card.hint, at, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT));
        root.addView(card, at + 1, original);
        root.addView(card.navigation(), at + 2);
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
        left=new Rail(-1);
        right=new Rail(1);
        dots=new Dots();
        hint = new TextView(getContext());
        hint.setText("Swipe left or right to switch");
        hint.setTextSize(14);
        hint.setTextColor(0xff50514e);
        hint.setPadding(dp(6),dp(4),dp(6),dp(6));
        hint.setVisibility(GONE);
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
        out.setCornerRadius(dp(11));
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
        Context c=getContext();
        LinearLayout group=new LinearLayout(c);
        group.setOrientation(LinearLayout.VERTICAL);
        group.addView(dots,new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT,dp(22)));
        LinearLayout bar=new LinearLayout(c);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(12),0,dp(12),0);
        bar.addView(previous,new LinearLayout.LayoutParams(0,dp(36),1f));
        bar.addView(count,new LinearLayout.LayoutParams(0,dp(36),1f));
        bar.addView(next,new LinearLayout.LayoutParams(0,dp(36),1f));
        group.addView(bar,new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT));
        return group;
    }
    @Override protected void onMeasure(int wspec,int hspec) {
        int w=MeasureSpec.getSize(wspec),h=MeasureSpec.getSize(hspec);
        if(w!=stageWidth||h!=stageHeight){
            stageWidth=w;stageHeight=h;
            int rail=OoonanaCarouselMetrics.rail(w,dp(44),dp(28));
            railsFit=rail>0;
            int margin=OoonanaCarouselMetrics.margin(w,rail,dp(8));
            FrameLayout.LayoutParams center=(FrameLayout.LayoutParams)scroll.getLayoutParams();
            center.leftMargin=margin;center.rightMargin=margin;
            resizeRail(left,rail,h,true);
            resizeRail(right,rail,h,false);
            updateRails();
        }
        super.onMeasure(wspec,hspec);
    }
    private void resizeRail(Rail v,int width,int h,boolean atLeft) {
        FrameLayout.LayoutParams lp=(FrameLayout.LayoutParams)v.getLayoutParams();
        lp.width=width;lp.height=Math.min(dp(134),Math.max(dp(36),h/2));
        lp.leftMargin=atLeft ? dp(4):0;lp.rightMargin=atLeft ? 0:dp(4);
    }
    private void updateRails() {
        left.present(page-1);
        right.present(page+1);
    }
    private final class Rail extends FrameLayout {
        private final ImageView image;
        private final TextView initial;
        Rail(final int delta) {
            super(OoonanaRecentsCarousel.this.getContext());
            setBackground(outline(0xffeaeae6,0xffa3a4a0));
            image = new ImageView(getContext());
            image.setScaleType(ImageView.ScaleType.FIT_CENTER);
            addView(image,new FrameLayout.LayoutParams(dp(25),dp(25),Gravity.CENTER));
            initial=new TextView(getContext());
            initial.setTextColor(INK);initial.setTextSize(15);initial.setGravity(Gravity.CENTER);
            addView(initial,new FrameLayout.LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.MATCH_PARENT));
            setOnClickListener(v->step(delta));
            setFocusable(true);
            setVisibility(GONE);
        }
        void present(int at) {
            if(!railsFit||at<0||at>=pages.size()){setVisibility(INVISIBLE);image.setImageDrawable(null);return;}
            Item item=items.get(pages.get(at));
            if(item==null){setVisibility(INVISIBLE);image.setImageDrawable(null);return;}
            String name=item.title.getText().toString().trim();
            setContentDescription(name+", select card");
            Drawable copy=item.icon==null||item.icon.getConstantState()==null?null:
                    item.icon.getConstantState().newDrawable(getResources()).mutate();
            image.setImageDrawable(copy);
            image.setVisibility(copy==null?GONE:VISIBLE);
            initial.setVisibility(copy==null?VISIBLE:GONE);
            initial.setText(name.isEmpty()?"•":name.substring(0,name.offsetByCodePoints(0,1)));
            setVisibility(VISIBLE);
        }
    }
    private final class Dots extends View {
        final Paint ink=new Paint(Paint.ANTI_ALIAS_FLAG);
        Dots(){super(OoonanaRecentsCarousel.this.getContext());setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);}
        @Override protected void onDraw(Canvas c) {
            int n=Math.min(9,pages.size()); if(n<2)return;
            int first=OoonanaCarouselMetrics.dotFirst(page,pages.size(),n);
            float gap=dp(12), x=(getWidth()-(n-1)*gap)/2f, y=getHeight()/2f;
            for(int i=0;i<n;i++) {
                boolean selected=first+i==page;
                ink.setColor(selected?INK:0xffa8a9a5); c.drawCircle(x+i*gap,y,dp(selected?3:2),ink);
            }
        }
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
        Drawable artwork=null;
        for (int i=0;i<labelAt;i++) if(row.getChildAt(i) instanceof ImageView)
            artwork=((ImageView)row.getChildAt(i)).getDrawable();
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
        row.setPadding(dp(10),dp(16),dp(10),dp(14));
        row.setMinimumHeight(dp(getResources().getConfiguration().screenHeightDp>=500 ? 169 : 100));
        TextView eyebrow=new TextView(getContext());
        eyebrow.setTextColor(0xff535451);eyebrow.setTextSize(11);eyebrow.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams titleParams=new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT);
        titleParams.bottomMargin=dp(10);
        for (int i = 0; i < labelAt; i++) {
            View icon = row.getChildAt(i);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(52), dp(52));
            lp.gravity = Gravity.CENTER;
            icon.setLayoutParams(lp);
            icon.setBackground(outline(0xffeaeae6,0xffb6b7b3));
            icon.setPadding(dp(6),dp(6),dp(6),dp(6));
        }
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT);
        lp.topMargin = labelAt > 0 ? dp(8) : 0;
        label.setLayoutParams(lp);
        label.setPadding(0, 0, 0, 0);
        label.setGravity(Gravity.CENTER);
        label.setMaxLines(2);
        label.setTextSize(23);
        label.setEllipsize(TextUtils.TruncateAt.END);
        box.getChildAt(1).setVisibility(View.GONE);
        box.setBackground(outline(PAPER, INK));
        row.addView(eyebrow,0,titleParams);
        TextView hint=new TextView(getContext());
        hint.setText("Tap to resume");hint.setTextColor(0xff50514e);hint.setTextSize(12);hint.setPadding(0,dp(5),0,0);hint.setGravity(Gravity.CENTER);
        row.addView(hint,new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
        items.put(box,new Item(label,eyebrow,artwork));
        if (controls.getChildCount() > 0) {
            controls.setPadding(dp(7),0,dp(7),dp(8));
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
        items.remove(child);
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
        Item view=items.get(selected);
        if(view!=null) {
            String name=view.title.getText().toString();
            view.eyebrow.setText("Desktop".equals(name)?"LAUNCHER":page==0?"MOST RECENT":"RECENT APP");
        }
        updateRails();
        hint.setVisibility(pages.size()>1?VISIBLE:GONE);
        dots.invalidate();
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
