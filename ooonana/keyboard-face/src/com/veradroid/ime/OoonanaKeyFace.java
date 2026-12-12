// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.ime;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.inputmethodservice.InputMethodService;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Draws key faces without changing the existing listener or input pipeline. */
final class OoonanaKeyFace extends TextView {
    private final Path icon;
    private final Paint iconPaint = new Paint();
    static TextView create(InputMethodService service, String label, float sp) {
        return new OoonanaKeyFace(service, label, sp);
    }

    private OoonanaKeyFace(InputMethodService service, String label, float sp) {
        super(service);
        boolean backspace = OoonanaKeyMetrics.isBackspace(label);
        boolean shift = "Shift".equals(label);
        icon = backspace || shift ? keyIcon(backspace) : null;
        iconPaint.setStyle(Paint.Style.STROKE);
        iconPaint.setStrokeWidth(3f);
        iconPaint.setStrokeCap(Paint.Cap.ROUND);
        iconPaint.setStrokeJoin(Paint.Join.ROUND);
        setText(label.equals("Enter") ? action(service.getCurrentInputEditorInfo()) : OoonanaKeyMetrics.displayLabel(label));
        setTextSize(sp);
        setTextColor(0xff000000);
        setIncludeFontPadding(false);
        setSingleLine(true);
        setPadding(0,0,0,0);
        if (backspace) {
            setContentDescription("Backspace");
        } else if (shift) {
            setContentDescription("Shift");
        } else if ("Sym".contentEquals(getText())) {
            setContentDescription("Symbols");
        }
    }

    private static Path keyIcon(boolean backspace) {
        Path p = new Path();
        if (backspace) {
            p.moveTo(9, 5); p.lineTo(22, 5); p.lineTo(22, 19);
            p.lineTo(9, 19); p.lineTo(2, 12); p.close();
            p.moveTo(12, 9); p.lineTo(18, 15);
            p.moveTo(18, 9); p.lineTo(12, 15);
        } else {
            p.moveTo(3, 12); p.lineTo(12, 3); p.lineTo(21, 12);
            p.lineTo(17, 12); p.lineTo(17, 20); p.lineTo(7, 20);
            p.lineTo(7, 12); p.close();
        }
        return p;
    }

    @Override protected void onDraw(Canvas canvas) {
        if (icon != null && !"CAPS".contentEquals(getText())) {
            float size = OoonanaKeyMetrics.iconSize(getWidth(), getHeight(), getResources().getDisplayMetrics().density);
            if (size >= getResources().getDisplayMetrics().density * 12) {
                int save = canvas.save();
                canvas.translate((getWidth() - size) * .5f, (getHeight() - size) * .5f);
                canvas.scale(size / 24f, size / 24f);
                iconPaint.setColor(getCurrentTextColor());
                canvas.drawPath(icon, iconPaint);
                canvas.restoreToCount(save);
                return;
            }
        }
        super.onDraw(canvas);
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

    /** Keep text edits and URL shortcuts; remove the in-keyboard Pinyin switch. */
    static void finishLetterRow(LinearLayout row) {
        if (row.getChildCount() != 8) return;
        View language = row.getChildAt(0);
        View number = row.getChildAt(4);
        if (!(number instanceof TextView) || !"123".contentEquals(((TextView) number).getText())) return;
        row.removeView(number);
        row.removeView(language);
        row.addView(number, 0);
        for (int i = 0; i < 7; i++) {
            View key = row.getChildAt(i);
            LinearLayout.LayoutParams params = (LinearLayout.LayoutParams) key.getLayoutParams();
            params.weight = OoonanaKeyMetrics.englishWeight(i);
            key.setLayoutParams(params);
        }
    }
}
