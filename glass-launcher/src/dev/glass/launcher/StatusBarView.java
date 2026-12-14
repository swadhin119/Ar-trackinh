// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextClock;
import android.widget.TextView;

/**
 * The home screen's own status bar, in place of the system's: time and date on the left,
 * network and the user's battery on the right, on a clear, glass or blue-gradient strip.
 */
final class StatusBarView extends LinearLayout {
    enum Look { CLEAR("Clear"), GLASS("Glass pill"), GRADIENT("Blue gradient");
        final String label; Look(String l) { label = l; } }

    final BatteryView battery;
    private final NetView net;
    private final TextClock time, date;

    StatusBarView(Context c) {
        super(c);
        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
        time = new TextClock(c);
        time.setFormat12Hour("h:mm");
        time.setFormat24Hour("H:mm");
        style(time, 15, true);
        date = new TextClock(c);
        date.setFormat12Hour("  EEE d MMM");
        date.setFormat24Hour("  EEE d MMM");
        style(date, 14, false);
        addView(time);
        addView(date);
        addView(new View(c), new LayoutParams(0, 1, 1f));
        net = new NetView(c);
        addView(net, new LayoutParams(dp(22), dp(16)));
        battery = new BatteryView(c);
        LayoutParams bl = new LayoutParams(-2, -2);
        bl.leftMargin = dp(10);
        addView(battery, bl);
    }

    void configure(Look look, Glass.Palette p, BatteryView.Style s, BatteryView.Tint t, boolean percent) {
        // A bar-style battery belongs under the strip, the full width: here it is a pill.
        battery.configure(s == BatteryView.Style.BAR ? BatteryView.Style.PILL : s, t, p, percent, false);
        switch (look) {
            case GLASS:
                setBackground(Glass.panel(getContext(), 16, p, false));
                setPadding(dp(16), dp(5), dp(14), dp(5));
                break;
            case GRADIENT: {
                GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT,
                        new int[] {Glass.alpha(p.accent, 0xB3), Glass.alpha(p.glow2, 0x80), Glass.alpha(p.glow1, 0xB3)});
                setBackground(g);
                setPadding(dp(18), dp(6), dp(16), dp(6));
                break;
            }
            default:
                setBackground(null);
                setPadding(dp(18), dp(6), dp(16), dp(6));
        }
    }

    private void style(TextView t, float sp, boolean bold) {
        t.setTextColor(Color.WHITE);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
        t.setShadowLayer(dp(2), 0, dp(0.5f), 0x66000000);
    }

    private int dp(float v) { return Glass.dp(getContext(), v); }

    /** Wi-Fi arcs, a cellular staircase, or a dash when offline. */
    static final class NetView extends View {
        private int kind;  // 0 none, 1 wifi, 2 cellular, 3 other
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF r = new RectF();
        private ConnectivityManager cm;
        private final ConnectivityManager.NetworkCallback cb = new ConnectivityManager.NetworkCallback() {
            @Override public void onCapabilitiesChanged(Network n, NetworkCapabilities caps) { set(caps); }
            @Override public void onLost(Network n) { post(() -> { kind = 0; invalidate(); }); }
        };

        NetView(Context c) {
            super(c);
            p.setColor(Color.WHITE);
        }

        private void set(NetworkCapabilities caps) {
            int k = caps == null ? 0
                    : caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ? 1
                    : caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ? 2 : 3;
            post(() -> { kind = k; invalidate(); });
        }

        @Override
        protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            cm = getContext().getSystemService(ConnectivityManager.class);
            try {
                Network n = cm.getActiveNetwork();
                set(n == null ? null : cm.getNetworkCapabilities(n));
                cm.registerDefaultNetworkCallback(cb);
            } catch (RuntimeException e) {
                cm = null;
            }
        }

        @Override
        protected void onDetachedFromWindow() {
            if (cm != null) {
                try { cm.unregisterNetworkCallback(cb); } catch (RuntimeException ignored) { }
            }
            super.onDetachedFromWindow();
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight();
            p.setStyle(Paint.Style.FILL);
            p.setAlpha(255);
            if (kind == 1) {
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(h * 0.13f);
                p.setStrokeCap(Paint.Cap.ROUND);
                float cx = w / 2, cy = h * 0.92f;
                for (int i = 1; i <= 3; i++) {
                    float rad = h * 0.27f * i;
                    r.set(cx - rad, cy - rad, cx + rad, cy + rad);
                    c.drawArc(r, -135, 90, false, p);
                }
                p.setStyle(Paint.Style.FILL);
                c.drawCircle(cx, cy - h * 0.04f, h * 0.09f, p);
            } else if (kind == 2 || kind == 3) {
                float bw = w / 6f;
                for (int i = 0; i < 4; i++) {
                    float bh = h * (0.35f + 0.2f * i);
                    r.set(i * bw * 1.5f + bw * 0.5f, h - bh, i * bw * 1.5f + bw * 1.5f, h);
                    c.drawRoundRect(r, bw / 3, bw / 3, p);
                }
            } else {
                p.setAlpha(150);
                r.set(w * 0.2f, h * 0.45f, w * 0.8f, h * 0.58f);
                c.drawRoundRect(r, h * 0.06f, h * 0.06f, p);
            }
        }
    }
}
