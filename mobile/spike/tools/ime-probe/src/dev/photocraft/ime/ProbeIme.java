package dev.photocraft.ime;

import android.inputmethodservice.InputMethodService;
import android.view.View;
import android.view.inputmethod.InputConnection;
import android.widget.Button;
import android.widget.LinearLayout;

/**
 * Deterministic IME for the mobile spike. It drives the four InputConnection
 * paths a Chinese IME uses (compose, commit, cancel, emoji) without needing a
 * language pack, so a text field can be tested on any emulator image.
 */
public class ProbeIme extends InputMethodService {
    @Override
    public View onCreateInputView() {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setBackgroundColor(0xFF1E1E1E);
        add(row, "compose", v -> connection().setComposingText("nihao", 1));
        add(row, "commit", v -> connection().commitText("\u4f60\u597d", 1));
        add(row, "cancel", v -> {
            connection().setComposingText("", 1);
            connection().finishComposingText();
        });
        add(row, "emoji", v -> connection().commitText("\ud83d\ude00", 1));
        return row;
    }

    private InputConnection connection() {
        return getCurrentInputConnection();
    }

    private void add(LinearLayout row, String label, View.OnClickListener action) {
        Button button = new Button(this);
        button.setText(label);
        button.setAllCaps(false);
        button.setOnClickListener(action);
        int width = (int) (88 * getResources().getDisplayMetrics().density);
        int height = (int) (44 * getResources().getDisplayMetrics().density);
        row.addView(button, new LinearLayout.LayoutParams(width, height));
    }
}
