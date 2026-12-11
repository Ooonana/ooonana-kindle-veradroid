// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.home;

import android.content.Context;
import android.content.pm.ResolveInfo;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.text.Editable;
import android.text.TextWatcher;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.WeakHashMap;

final class OoonanaGrid {
    private static final WeakHashMap<BlocksHome, String> queries = new WeakHashMap<BlocksHome, String>();
    private OoonanaGrid() {}
    static int dp(Context c, float value) {
        return Math.round(value * c.getResources().getDisplayMetrics().density);
    }
    static int columns(Context c) {
        int width = c.getResources().getConfiguration().screenWidthDp;
        return width > 0 && width < 320 ? 3 : 4;
    }
    static int cellHeight(Context c) {
        return dp(c, c.getResources().getConfiguration().fontScale >= 1.25f ? 120 : 101);
    }
    static String normalized(String value) {
        return value == null ? "" : value.trim().toLowerCase(Locale.ROOT);
    }
    static List<ResolveInfo> items(List<ResolveInfo> source, BlocksHome owner,
                                   HomeActivity activity, LinearLayout grid) {
        String query = normalized(queries.get(owner));
        List<ResolveInfo> result = new ArrayList<ResolveInfo>(source.size()+1);
        if (query.isEmpty() || "app store".contains(query)) result.add(null);
        for (ResolveInfo app : source) {
            if (query.isEmpty() || normalized(activity.labelFor(app)).contains(query)) result.add(app);
        }
        if (result.isEmpty()) {
            TextView empty = new TextView(grid.getContext());
            empty.setText("No matching apps");
            empty.setTextColor(Color.DKGRAY);
            empty.setTextSize(15);
            empty.setPadding(0,dp(grid.getContext(),20),0,0);
            empty.setGravity(Gravity.CENTER);
            grid.addView(empty, new LinearLayout.LayoutParams(-1,-2));
        }
        return result;
    }
    static void addSearch(final LinearLayout page, final BlocksHome owner) {
        Context context = page.getContext();
        page.setFocusableInTouchMode(true);
        page.requestFocus();
        final EditText input = new EditText(context);
        input.setHint("Search apps");
        input.setSingleLine(true);
        input.setTextColor(Color.BLACK);
        input.setHintTextColor(Color.DKGRAY);
        input.setTextSize(15);
        input.setInputType(InputType.TYPE_CLASS_TEXT);
        input.setImeOptions(EditorInfo.IME_ACTION_SEARCH | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
        input.setPadding(dp(context,12),0,dp(context,12),0);
        GradientDrawable frame = new GradientDrawable();
        frame.setColor(Color.WHITE);
        frame.setCornerRadius(dp(context,7));
        frame.setStroke(dp(context,1),Color.GRAY);
        input.setBackground(frame);
        String existing = queries.get(owner);
        if (existing != null) input.setText(existing);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1,dp(context,42));
        lp.setMargins(dp(context,16),0,dp(context,16),dp(context,7));
        page.addView(input,lp);
        input.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s,int start,int count,int after) {}
            @Override public void onTextChanged(CharSequence s,int start,int before,int count) {
                if (s.length()==0) queries.remove(owner); else queries.put(owner,s.toString());
                owner.renderOoonanaApps();
            }
            @Override public void afterTextChanged(Editable s) {}
        });
        input.setOnEditorActionListener((v, action, event) -> {
            if (action != EditorInfo.IME_ACTION_SEARCH) return false;
            InputMethodManager manager = (InputMethodManager) v.getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
            if (manager != null) manager.hideSoftInputFromWindow(v.getWindowToken(),0);
            page.requestFocus();
            return true;
        });
    }
    static void style(LinearLayout tile) {
        final Context c = tile.getContext();
        StateListDrawable state = new StateListDrawable();
        state.addState(new int[]{android.R.attr.state_pressed},new ColorDrawable(0xffdddddd));
        state.addState(new int[0],new ColorDrawable(Color.TRANSPARENT));
        tile.setBackground(state);
        tile.setPadding(dp(c,3),dp(c,2),dp(c,3),dp(c,2));
        if (tile.getChildCount()>0) {
            View icon = tile.getChildAt(0);
            icon.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            LinearLayout.LayoutParams lp = (LinearLayout.LayoutParams)icon.getLayoutParams();
            lp.width = lp.height = dp(c,46);
            icon.setLayoutParams(lp);
        }
        if (tile.getChildCount()>1 && tile.getChildAt(1) instanceof TextView) {
            TextView label = (TextView) tile.getChildAt(1);
            label.setTextSize(13);
            label.setTypeface(Typeface.DEFAULT,Typeface.BOLD);
            label.setPadding(0,dp(c,6),0,0);
            tile.setContentDescription(label.getText());
            label.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        }
    }
}
