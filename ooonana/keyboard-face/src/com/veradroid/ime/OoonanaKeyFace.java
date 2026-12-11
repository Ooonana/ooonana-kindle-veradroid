// SPDX-License-Identifier: GPL-3.0-or-later
package com.veradroid.ime;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.inputmethodservice.InputMethodService;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Draws key faces without changing the existing listener or input pipeline. */
final class OoonanaKeyFace extends TextView {
    private final boolean backspace;
    private Paint iconPaint;
    private Path iconPath;

    static TextView create(InputMethodService service, String label, float sp) {
        return new OoonanaKeyFace(service, label, sp);
    }

    private OoonanaKeyFace(InputMethodService service, String label, float sp) {
        super(service);
        backspace=OoonanaKeyMetrics.isBackspace(label);
        setText(label.equals("Enter") ? action(service.getCurrentInputEditorInfo()) : label);
        setTextSize(sp);
        setTextColor(0xff000000);
        setIncludeFontPadding(false);
        setSingleLine(true);
        setPadding(0,0,0,0);
        if (backspace) {
            setContentDescription("Backspace");
            iconPaint=new Paint(Paint.ANTI_ALIAS_FLAG);
            iconPaint.setStyle(Paint.Style.STROKE);
            iconPaint.setStrokeWidth(1.65f);
            iconPaint.setStrokeCap(Paint.Cap.ROUND);
            iconPaint.setStrokeJoin(Paint.Join.ROUND);
            iconPath=new Path();
            iconPath.moveTo(9,5); iconPath.lineTo(22,5); iconPath.lineTo(22,19);
            iconPath.lineTo(9,19); iconPath.lineTo(2,12); iconPath.close();
            iconPath.moveTo(12,9); iconPath.lineTo(18,15);
            iconPath.moveTo(18,9); iconPath.lineTo(12,15);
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
        if (!backspace && View.MeasureSpec.getMode(widthSpec)==View.MeasureSpec.EXACTLY) {
            float width=View.MeasureSpec.getSize(widthSpec);
            float density=getResources().getDisplayMetrics().density;
            float natural=getPaint().measureText(getText().toString())/getTextScaleX();
            float scale=OoonanaKeyMetrics.textScale(width,natural,density);
            if(Math.abs(scale-getTextScaleX())>.003f) setTextScaleX(scale);
        }
        super.onMeasure(widthSpec,heightSpec);
    }

    @Override protected void onDraw(Canvas c) {
        if (!backspace) { super.onDraw(c); return; }
        float size=OoonanaKeyMetrics.iconSize(getWidth(),getHeight(),getResources().getDisplayMetrics().density);
        if (size<=0) return;
        int save=c.save();
        c.translate((getWidth()-size)*.5f,(getHeight()-size)*.5f);
        c.scale(size/24f,size/24f);
        iconPaint.setColor(getCurrentTextColor());
        c.drawPath(iconPath,iconPaint);
        c.restoreToCount(save);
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
