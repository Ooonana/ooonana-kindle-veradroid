// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.ime;

import android.content.Context;
import android.graphics.Typeface;
import android.inputmethodservice.InputMethodService;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Draws key faces without changing the existing listener or input pipeline. */
final class OoonanaKeyFace extends TextView {
    static TextView create(InputMethodService service, String label, float sp) {
        return new OoonanaKeyFace(service, label, sp);
    }

    private OoonanaKeyFace(InputMethodService service, String label, float sp) {
        super(service);
        boolean backspace=OoonanaKeyMetrics.isBackspace(label);
        setText(label.equals("Enter") ? action(service.getCurrentInputEditorInfo()) : OoonanaKeyMetrics.displayLabel(label));
        setTextSize(sp);
        setTextColor(0xff000000);
        setIncludeFontPadding(false);
        setSingleLine(true);
        setPadding(0,0,0,0);
        if (backspace) {
            setContentDescription("Backspace");
            setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        } else if ("Sym".contentEquals(getText())) {
            setContentDescription("Symbols");
        }
    }

    private static String action(EditorInfo editor) {
        if (editor==null || (editor.imeOptions & EditorInfo.IME_FLAG_NO_ENTER_ACTION)!=0) return "Enter";
        switch(editor.imeOptions & EditorInfo.IME_MASK_ACTION) {
            case EditorInfo.IME_ACTION_SEARCH: return "Search";
            case EditorInfo.IME_ACTION_DONE: return "Done";
            case EditorInfo.IME_ACTION_GO: return "Go";
            case EditorInfo.IME_ACTION_NEXT: return "Next";
            case EditorInfo.IME_ACTION_PREVIOUS: return "Prev";
            case EditorInfo.IME_ACTION_SEND: return "Send";
            default: return "Enter";
        }
    }

    @Override protected void onMeasure(int widthSpec,int heightSpec) {
        if (View.MeasureSpec.getMode(widthSpec)==View.MeasureSpec.EXACTLY) {
            float width=View.MeasureSpec.getSize(widthSpec);
            float density=getResources().getDisplayMetrics().density;
            float natural=getPaint().measureText(getText().toString())/getTextScaleX();
            float scale=OoonanaKeyMetrics.textScale(width,natural,density);
            if(Math.abs(scale-getTextScaleX())>.003f) setTextScaleX(scale);
        }
        super.onMeasure(widthSpec,heightSpec);
    }

    /** Keep all eight controls. Move 123 left and language to the right. */
    static void finishLetterRow(LinearLayout row) {
        if (row.getChildCount()!=8) return;
        View language=row.getChildAt(0);
        View number=row.getChildAt(4);
        if (!(language instanceof TextView) || !(number instanceof TextView) ||
            !"123".contentEquals(((TextView)number).getText())) return;
        row.removeView(number);
        row.addView(number,0);
        row.removeView(language);
        row.addView(language);
        for(int i=0;i<8;i++) {
            View key=row.getChildAt(i);
            LinearLayout.LayoutParams params=(LinearLayout.LayoutParams)key.getLayoutParams();
            params.weight=OoonanaKeyMetrics.weight(i);
            key.setLayoutParams(params);
        }
        language.setOnLongClickListener(v->{
            InputMethodManager manager=(InputMethodManager)v.getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
            if (manager==null) return false;
            manager.showInputMethodPicker();
            return true;
        });
    }
}
