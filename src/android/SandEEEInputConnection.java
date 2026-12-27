package com.prestosilver.sandeee; 

import android.view.KeyEvent;
import android.view.inputmethod.BaseInputConnection;

public class SandEEEInputConnection extends BaseInputConnection {
    public SandEEEInputConnection(SandEEESurfaceView targetView) {
        super(targetView, false);
    }

    @Override
    public boolean setComposingText(CharSequence text, int newCursorPosition) {
        SandEEEActivity.pushPreviewResetEventNative();
        for (int codepoint : text.codePoints().toArray()) {
            SandEEEActivity.pushPreviewCharEventNative(codepoint);
        }
        super.setComposingText(text, newCursorPosition);
        return true;
    }

    @SuppressWarnings("deprecation") // KeyEvent.getCharacters
    @Override
    public boolean sendKeyEvent(KeyEvent event) {
        String characters = event.getCharacters();
        if (characters != null) {
            for (int codepoint : characters.codePoints().toArray()) {
                SandEEEActivity.pushCharEventNative(codepoint);
            }
        }
        int codepoint = event.getUnicodeChar();
        if (codepoint >= ' ') {
            if (event.getAction() == KeyEvent.ACTION_DOWN) {
                SandEEEActivity.pushCharEventNative(codepoint);
            }
        } else {
            super.sendKeyEvent(event);
        }
        return true;
    }
}
