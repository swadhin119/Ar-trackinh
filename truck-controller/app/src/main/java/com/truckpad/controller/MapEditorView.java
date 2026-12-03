package com.truckpad.controller;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.View;

/**
 * Full-screen, see-through overlay shown on top of the game. Drag each marker onto the
 * game's own on-screen control. Wheel / slider markers have a ◉ handle to set the size.
 */
public class MapEditorView extends View {

    public interface Listener {
        void onAdd();
        void onSave();
        void onCancel();
        void onTargetTap(Mapping.Target t);
    }

    private final Mapping mapping;
    private final Listener listener;
    private final float dp;
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF[] bar = {new RectF(), new RectF(), new RectF()};
    private final String[] barText = {"＋ Add", "✓ Save", "✕ Cancel"};
    private final int[] loc = new int[2];
    private int screenW = 1, screenH = 1;

    private Mapping.Target drag;
    private boolean resizing, moved;
    private float downX, downY, startX, startY, startR;

    public MapEditorView(Context c, Mapping mapping, Listener l) {
        super(c);
        this.mapping = mapping;
        this.listener = l;
        dp = getResources().getDisplayMetrics().density;
        stroke.setStyle(Paint.Style.STROKE);
        text.setTextAlign(Paint.Align.CENTER);
        text.setFakeBoldText(true);
        text.setColor(0xFFFFFFFF);
    }

    public void setScreen(int w, int h) { screenW = Math.max(1, w); screenH = Math.max(1, h); invalidate(); }

    // screen <-> view coordinates (the overlay may not start exactly at 0,0)
    private float vx(float frac) { getLocationOnScreen(loc); return frac * screenW - loc[0]; }
    private float vy(float frac) { getLocationOnScreen(loc); return frac * screenH - loc[1]; }

    private float markerR() { return 24 * dp; }

    @Override protected void onDraw(Canvas c) {
        c.drawColor(0x55000000);
        for (Mapping.Target t : mapping.targets) {
            float x = vx(t.x), y = vy(t.y);
            boolean sel = t == drag;
            if (t.isArea()) {
                float rad = t.r * screenW;
                stroke.setStrokeWidth(3 * dp);
                stroke.setColor(sel ? 0xFFFFB020 : 0xFF4FC3F7);
                if (t.src == Mapping.SRC_WHEEL) {
                    c.drawCircle(x, y, rad, stroke);
                    fill.setColor(0x334FC3F7);
                    c.drawCircle(x, y, rad, fill);
                    fill.setColor(0xFFFFB020);
                    c.drawCircle(x, y - rad, 6 * dp, fill); // grab point
                } else {
                    c.drawLine(x - rad, y, x + rad, y, stroke);
                }
                fill.setColor(0xFFFFB020);
                c.drawCircle(x + rad, y, 11 * dp, fill); // resize handle
                text.setTextSize(11 * dp);
                text.setColor(0xFF000000);
                c.drawText("◉", x + rad, y + 4 * dp, text);
                text.setColor(0xFFFFFFFF);
                fill.setColor(0xCC000000);
                c.drawCircle(x, y, 5 * dp, fill);
                label(c, t.label() + (t.src == Mapping.SRC_WHEEL ? " (" + t.deg + "°)" : ""), x, y - 10 * dp);
            } else {
                fill.setColor(sel ? 0xCCFFB020 : 0xAA2E7D32);
                c.drawCircle(x, y, markerR(), fill);
                stroke.setStrokeWidth(2 * dp);
                stroke.setColor(0xFFFFFFFF);
                c.drawCircle(x, y, markerR(), stroke);
                c.drawLine(x - 6 * dp, y, x + 6 * dp, y, stroke);
                c.drawLine(x, y - 6 * dp, x, y + 6 * dp, stroke);
                label(c, t.label(), x, y + markerR() + 14 * dp);
            }
        }
        // toolbar
        float bw = 96 * dp, bh = 40 * dp, gap = 8 * dp;
        float left = getWidth() / 2f - (bw * 3 + gap * 2) / 2f, top = 10 * dp;
        int[] colors = {0xFF1565C0, 0xFF2E7D32, 0xFF5A1E1E};
        for (int i = 0; i < 3; i++) {
            bar[i].set(left + i * (bw + gap), top, left + i * (bw + gap) + bw, top + bh);
            fill.setColor(colors[i]);
            c.drawRoundRect(bar[i], 10 * dp, 10 * dp, fill);
            text.setTextSize(15 * dp);
            c.drawText(barText[i], bar[i].centerX(), bar[i].centerY() + 5 * dp, text);
        }
        text.setTextSize(12 * dp);
        c.drawText("Har marker ko drag karke game ke button/pedal/steering ke upar rakho · Tap = options",
                getWidth() / 2f, top + bh + 18 * dp, text);
    }

    private void label(Canvas c, String s, float x, float y) {
        text.setTextSize(12 * dp);
        float w = text.measureText(s) + 10 * dp;
        fill.setColor(0xCC000000);
        c.drawRoundRect(x - w / 2, y - 13 * dp, x + w / 2, y + 5 * dp, 5 * dp, 5 * dp, fill);
        c.drawText(s, x, y, text);
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        float x = e.getX(), y = e.getY();
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                for (int i = 0; i < 3; i++) if (bar[i].contains(x, y)) {
                    if (i == 0) listener.onAdd(); else if (i == 1) listener.onSave(); else listener.onCancel();
                    return true;
                }
                drag = null; resizing = false; moved = false;
                downX = x; downY = y;
                // handles first, then markers (top-most last drawn)
                for (int i = mapping.targets.size() - 1; i >= 0 && drag == null; i--) {
                    Mapping.Target t = mapping.targets.get(i);
                    if (t.isArea() && Math.hypot(x - (vx(t.x) + t.r * screenW), y - vy(t.y)) < 22 * dp) {
                        drag = t; resizing = true;
                    }
                }
                for (int i = mapping.targets.size() - 1; i >= 0 && drag == null; i--) {
                    Mapping.Target t = mapping.targets.get(i);
                    float hitR = t.isArea() ? Math.max(markerR(), t.src == Mapping.SRC_WHEEL ? t.r * screenW * 0.6f : markerR())
                            : markerR() * 1.3f;
                    if (Math.hypot(x - vx(t.x), y - vy(t.y)) < hitR) drag = t;
                }
                if (drag != null) { startX = drag.x; startY = drag.y; startR = drag.r; }
                invalidate();
                return true;
            case MotionEvent.ACTION_MOVE:
                if (drag == null) return true;
                if (Math.hypot(x - downX, y - downY) > 8 * dp) moved = true;
                if (!moved) return true;
                if (resizing) {
                    drag.r = Math.max(0.02f, Math.min(0.45f, startR + (x - downX) / screenW));
                } else {
                    drag.x = Math.max(0, Math.min(1, startX + (x - downX) / screenW));
                    drag.y = Math.max(0, Math.min(1, startY + (y - downY) / screenH));
                }
                invalidate();
                return true;
            case MotionEvent.ACTION_UP:
                if (drag != null && !moved) listener.onTargetTap(drag);
                return true;
        }
        return true;
    }
}
