package com.prestosilver.sandeee; 

import android.view.MotionEvent;
import android.view.SurfaceView;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;

public class SandEEESurfaceView extends SurfaceView {
    SandEEEInputConnection inputConnection;

    public SandEEESurfaceView(SandEEEActivity context) {
        super(context);
        inputConnection = new SandEEEInputConnection(this);
    }

    @Override
    public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
        outAttrs.inputType = EditorInfo.TYPE_CLASS_TEXT;
        return inputConnection;
    }

    @Override
    public boolean onCapturedPointerEvent(MotionEvent event) {
        SandEEEActivity.onCapturedPointerEventNative((int)event.getX(0), (int)event.getY(0));
        return true;
    }
}
