// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.os.SystemClock;
import android.view.View;

/**
 * The built-in background: a deep blue gradient with soft glowing blobs of the theme's colours
 * that drift slowly (about 20 frames a second, and not at all in smooth mode or when hidden).
 */
final class AuroraView extends View {
    private static final long FRAME_MS = 50;

    private Glass.Palette palette = Glass.Palette.OCEAN;
    private boolean moving = true, running;
    private final Paint base = new Paint();
    private final Paint blob = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final long start = SystemClock.uptimeMillis();

    AuroraView(Context c) {
        super(c);
    }

    void setPalette(Glass.Palette p, boolean moving) {
        palette = p;
        this.moving = moving;
        base.setShader(null);
        invalidate();
    }

    /** Animates while the home screen is shown. */
    void setRunning(boolean on) {
        running = on;
        if (on) invalidate();
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        base.setShader(null);
    }

    @Override
    protected void onDraw(Canvas c) {
        int w = getWidth(), h = getHeight();
        if (w == 0 || h == 0) return;
        if (base.getShader() == null)
            base.setShader(new LinearGradient(0, 0, w * 0.3f, h, palette.top, palette.bottom, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, base);

        double t = moving ? (SystemClock.uptimeMillis() - start) / 9000.0 : 0;
        float m = Math.max(w, h);
        drawBlob(c, w * (0.18f + 0.10f * (float) Math.sin(t)), h * (0.22f + 0.06f * (float) Math.cos(t * 0.8)),
                m * 0.55f, palette.accent, 0xB3);
        drawBlob(c, w * (0.85f + 0.08f * (float) Math.cos(t * 0.7)), h * (0.35f + 0.10f * (float) Math.sin(t * 0.9)),
                m * 0.45f, palette.glow2, 0x99);
        drawBlob(c, w * (0.45f + 0.15f * (float) Math.sin(t * 0.6 + 1)), h * (0.88f + 0.05f * (float) Math.cos(t)),
                m * 0.50f, palette.glow1, 0x8C);

        if (moving && running) postInvalidateDelayed(FRAME_MS);
    }

    private void drawBlob(Canvas c, float x, float y, float r, int color, int a) {
        blob.setShader(new RadialGradient(x, y, r, new int[] {Glass.alpha(color, a), Glass.alpha(color, 0)},
                null, Shader.TileMode.CLAMP));
        c.drawCircle(x, y, r, blob);
    }
}
