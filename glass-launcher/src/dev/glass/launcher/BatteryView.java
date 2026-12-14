// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.BatteryManager;
import android.os.SystemClock;
import android.view.View;

/**
 * The battery, drawn in one of the user's styles and colours, with a bolt and a slow glow
 * while charging. It follows the system's battery broadcasts by itself.
 */
final class BatteryView extends View {
    enum Style { PILL("Pill"), RING("Ring"), BAR("Bar"), TEXT("Percent only");
        final String label; Style(String l) { label = l; } }
    enum Tint { AUTO("Auto (green / amber / red)"), THEME("Theme blue"), WHITE("White"), RAINBOW("Blue-violet gradient");
        final String label; Tint(String l) { label = l; } }

    private Style style = Style.PILL;
    private Tint tint = Tint.AUTO;
    private Glass.Palette palette = Glass.Palette.OCEAN;
    private boolean showPercent = true, large;
    private int level = -1;
    private boolean charging;
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();
    private final Path bolt = new Path();

    private final BroadcastReceiver receiver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { read(i); }
    };

    BatteryView(Context c) {
        super(c);
    }

    void configure(Style s, Tint t, Glass.Palette pal, boolean percent, boolean large) {
        style = s;
        tint = t;
        palette = pal;
        showPercent = percent;
        this.large = large;
        requestLayout();
        invalidate();
    }

    int level() { return level; }
    boolean charging() { return charging; }

    /** The battery now, from the sticky broadcast. */
    static Intent sticky(Context c) {
        return c.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        read(getContext().registerReceiver(receiver, new IntentFilter(Intent.ACTION_BATTERY_CHANGED)));
    }

    @Override
    protected void onDetachedFromWindow() {
        getContext().unregisterReceiver(receiver);
        super.onDetachedFromWindow();
    }

    private void read(Intent i) {
        if (i == null) return;
        int l = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1), s = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
        int status = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1);
        level = l < 0 ? -1 : Math.round(l * 100f / Math.max(1, s));
        charging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL;
        invalidate();
    }

    private float bigScale = 2.2f;

    /** Size factor used when the view is "large" (default 2.2). */
    void setBigScale(float k) { bigScale = k; requestLayout(); invalidate(); }

    private int dp(float v) { return Glass.dp(getContext(), v); }

    @Override
    protected void onMeasure(int w, int h) {
        float k = large ? bigScale : 1f;
        int width, height;
        switch (style) {
            case RING: width = height = dp(22 * k); break;
            case BAR: width = MeasureSpec.getSize(w); height = dp(4 * k); break;
            case TEXT: width = dp(40 * k); height = dp(18 * k); break;
            default: width = dp(28 * k); height = dp(13 * k); break;
        }
        if (showPercent && (style == Style.PILL || style == Style.RING) && !large) width += dp(36);
        setMeasuredDimension(resolveSize(width, w), resolveSize(height, h));
    }

    private int fillColor(float x0, float x1) {
        switch (tint) {
            case THEME: return palette.glow1;
            case WHITE: return 0xFFFFFFFF;
            case RAINBOW: return palette.accent;
            default:
                if (charging) return 0xFF34D399;
                return level <= 15 ? 0xFFF87171 : level <= 30 ? 0xFFFBBF24 : 0xFF4ADE80;
        }
    }

    private void paintFill(float x0, float y0, float x1, float y1) {
        if (tint == Tint.RAINBOW)
            p.setShader(new LinearGradient(x0, y0, x1, y1, new int[] {palette.glow1, palette.accent, palette.glow2},
                    null, Shader.TileMode.CLAMP));
        else {
            p.setShader(null);
            p.setColor(fillColor(x0, x1));
        }
    }

    /** 0..1: brightness of the charging glow, breathing every two seconds. */
    private float pulse() {
        double t = (SystemClock.uptimeMillis() % 2000) / 2000.0;
        return (float) (0.5 + 0.5 * Math.sin(t * Math.PI * 2));
    }

    @Override
    protected void onDraw(Canvas c) {
        if (level < 0) return;
        float f = level / 100f;
        int w = getWidth(), h = getHeight();
        float k = large ? bigScale : 1f;
        p.setStyle(Paint.Style.FILL);
        p.setShader(null);
        switch (style) {
            case BAR: {
                float rad = h / 2f;
                p.setColor(0x33FFFFFF);
                r.set(0, 0, w, h);
                c.drawRoundRect(r, rad, rad, p);
                paintFill(0, 0, w, 0);
                if (charging) p.setAlpha(Math.round(170 + 85 * pulse()));
                r.set(0, 0, Math.max(h, w * f), h);
                c.drawRoundRect(r, rad, rad, p);
                p.setAlpha(255);
                break;
            }
            case RING: {
                float size = dp(22 * k), stroke = dp(3 * k);
                r.set(stroke / 2, (h - size) / 2 + stroke / 2, size - stroke / 2, (h + size) / 2 - stroke / 2);
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(stroke);
                p.setStrokeCap(Paint.Cap.ROUND);
                p.setColor(0x40FFFFFF);
                c.drawOval(r, p);
                paintFill(r.left, r.top, r.right, r.bottom);
                c.drawArc(r, -90, 360 * f, false, p);
                p.setStyle(Paint.Style.FILL);
                p.setShader(null);
                if (charging) drawBolt(c, r.centerX(), r.centerY(), size * 0.42f);
                else if (large) text(c, level + "", r.centerX(), r.centerY(), size * 0.32f);
                if (showPercent && !large) text(c, level + "%", size + dp(18), h / 2f, dp(12.5f));
                break;
            }
            case TEXT:
                text(c, (charging ? "⚡" : "") + level + "%", w / 2f, h / 2f, dp(13.5f * k));
                break;
            default: {
                float bw = dp(25 * k), bh = dp(12 * k), top = (h - bh) / 2f, rad = dp(3.5f * k);
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(dp(1.1f * k));
                p.setColor(0x99FFFFFF);
                r.set(0, top, bw, top + bh);
                c.drawRoundRect(r, rad, rad, p);
                p.setStyle(Paint.Style.FILL);
                r.set(bw + dp(1), top + bh * 0.32f, bw + dp(2.6f * k), top + bh * 0.68f);
                c.drawRoundRect(r, dp(1), dp(1), p);
                float in = dp(2 * k);
                paintFill(in, 0, bw - in, 0);
                if (charging) p.setAlpha(Math.round(180 + 75 * pulse()));
                r.set(in, top + in, in + Math.max(dp(2), (bw - 2 * in) * f), top + bh - in);
                c.drawRoundRect(r, rad - in / 2, rad - in / 2, p);
                p.setAlpha(255);
                p.setShader(null);
                if (charging) drawBolt(c, bw / 2, top + bh / 2, bh * 0.85f);
                if (showPercent && !large) text(c, level + "%", bw + dp(20), h / 2f, dp(12.5f));
                break;
            }
        }
        if (charging) postInvalidateDelayed(66);
    }

    private void drawBolt(Canvas c, float cx, float cy, float s) {
        bolt.reset();
        bolt.moveTo(cx + s * 0.10f, cy - s * 0.55f);
        bolt.lineTo(cx - s * 0.32f, cy + s * 0.08f);
        bolt.lineTo(cx - s * 0.02f, cy + s * 0.08f);
        bolt.lineTo(cx - s * 0.12f, cy + s * 0.55f);
        bolt.lineTo(cx + s * 0.32f, cy - s * 0.10f);
        bolt.lineTo(cx + s * 0.02f, cy - s * 0.10f);
        bolt.close();
        p.setShader(null);
        p.setColor(0xFFFFFFFF);
        p.setShadowLayer(dp(2), 0, 0, 0x99000000);
        c.drawPath(bolt, p);
        p.clearShadowLayer();
    }

    private void text(Canvas c, String s, float cx, float cy, float size) {
        p.setShader(null);
        p.setColor(0xFFFFFFFF);
        p.setTextSize(size);
        p.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        p.setTextAlign(Paint.Align.CENTER);
        Paint.FontMetrics fm = p.getFontMetrics();
        c.drawText(s, cx, cy - (fm.ascent + fm.descent) / 2, p);
    }
}
