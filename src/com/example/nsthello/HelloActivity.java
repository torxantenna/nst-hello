package com.example.nsthello;

import android.app.Activity;
import android.os.Bundle;
import android.view.KeyEvent;
import android.view.View;
import android.widget.Button;
import android.widget.TextView;

/**
 * A minimal Hello World for the Nook Simple Touch (Android 2.1, API 7).
 *
 * It uses only APIs from API level 7: no fragments, no support library,
 * no ActionBar. Anonymous classes instead of lambdas keep it plain.
 */
public class HelloActivity extends Activity {

    private static final String STATE_TAPS = "taps";

    // Key codes the NST's four side page-turn buttons send. 92/93 match the
    // later KEYCODE_PAGE_UP/DOWN; none of them are constants in the API 7 SDK.
    private static final int KEY_NOOK_LEFT_UPPER = 92;  // KEYCODE_PAGE_UP
    private static final int KEY_NOOK_LEFT_LOWER = 93;  // KEYCODE_PAGE_DOWN
    private static final int KEY_NOOK_RIGHT_UPPER = 94;
    private static final int KEY_NOOK_RIGHT_LOWER = 95;

    private int taps;
    private TextView counter;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.main);

        counter = (TextView) findViewById(R.id.counter);
        if (savedInstanceState != null) {
            taps = savedInstanceState.getInt(STATE_TAPS, 0);
        }
        showTaps();

        Button tap = (Button) findViewById(R.id.tap_button);
        tap.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                addTap();
            }
        });

        Button close = (Button) findViewById(R.id.close_button);
        close.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                finish();
            }
        });
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent event) {
        switch (keyCode) {
            case KEY_NOOK_LEFT_UPPER:
            case KEY_NOOK_LEFT_LOWER:
            case KEY_NOOK_RIGHT_UPPER:
            case KEY_NOOK_RIGHT_LOWER:
                addTap();
                return true;
            default:
                return super.onKeyDown(keyCode, event);
        }
    }

    @Override
    protected void onSaveInstanceState(Bundle outState) {
        super.onSaveInstanceState(outState);
        outState.putInt(STATE_TAPS, taps);
    }

    private void addTap() {
        taps++;
        showTaps();
    }

    private void showTaps() {
        if (taps == 0) {
            counter.setText(R.string.taps_zero);
        } else {
            counter.setText(getString(R.string.taps_format, taps));
        }
    }
}
