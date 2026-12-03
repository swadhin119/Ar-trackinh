package com.truckpad.controller;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.util.SparseArray;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;

import java.util.ArrayList;
import java.util.List;

/** Draws the controls, handles multi-touch while playing and drag/resize while editing. */
public class ControllerView extends View {

    public interface Listener {
        void onWidgetEdit(Widget w);
        void onLayoutChanged();
    }

    private final Store store;
    private final HidGamepad pad;
    private Listener listener;
    private List<Widget> widgets = new ArrayList<>();

    private boolean editMode;
    private Widget selected;

    // steering
    private float tiltDeg;            // from sensor (already centred)
    private float wheelDeg;           // touch wheel angle
    private float steerOut;           // final -1..1 after processing
    private final SparseArray<Widget> touchOwner = new SparseArray<>();
    private final SparseArray<float[]> wheelTouch = new SparseArray<>(); // {lastFingerAngle}

    // edit drag state
    private int editPointer = -1;
    private boolean resizing, moved;
    private float downX, downY, startX, startY, startW, startH;
    private long downTime;

    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dash = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();
    private final Path path = new Path();
    private final float dp;

    public ControllerView(Context c, Store store, HidGamepad pad) {
        super(c);
        this.store = store;
        this.pad = pad;
        dp = getResources().getDisplayMetrics().density;
        stroke.setStyle(Paint.Style.STROKE);
        text.setColor(0xFFFFFFFF);
        text.setTextAlign(Paint.Align.CENTER);
        text.setFakeBoldText(true);
        dash.setStyle(Paint.Style.STROKE);
        dash.setStrokeWidth(2 * dp);
        dash.setPathEffect(new DashPathEffect(new float[]{8 * dp, 6 * dp}, 0));
        setHapticFeedbackEnabled(true);
    }

    public void setListener(Listener l) { listener = l; }
    public void setWidgets(List<Widget> list) { widgets = list; selected = null; touchOwner.clear(); invalidate(); }
    public List<Widget> getWidgets() { return widgets; }
    public float getSteerOut() { return steerOut; }

    public void setEditMode(boolean e) {
        editMode = e;
        selected = null;
        touchOwner.clear();
        wheelTouch.clear();
        for (Widget g : widgets) { g.pressed = false; g.latched = false; g.value = 0; g.hat = HidGamepad.HAT_CENTER; }
        pad.releaseAll();
        invalidate();
    }

    public boolean isEditMode() { return editMode; }
    public Widget getSelected() { return selected; }

    public void setTiltDeg(float deg) { tiltDeg = deg; }

    // ------------------------------------------------------------------ frame tick

    private void tick() {
        // ---- steering
        float raw;
        if (store.tiltSteering) {
            raw = tiltDeg / Math.max(10, store.steerRange);
        } else {
            if (wheelTouch.size() == 0 && store.autoCenter) {
                wheelDeg *= 0.82f;
                if (Math.abs(wheelDeg) < 0.2f) wheelDeg = 0;
            }
            raw = wheelDeg / Math.max(10, store.steerRange);
        }
        raw = Math.max(-1f, Math.min(1f, raw));
        float dz = store.deadzone / 100f;
        float a = Math.abs(raw);
        a = a < dz ? 0 : (a - dz) / (1 - dz);
        float exp = (float) Math.pow(2, (50 - store.sensitivity) / 50.0);
        a = (float) Math.pow(a, exp);
        float target = Math.signum(raw) * a;
        if (store.invert) target = -target;
        float alpha = 1f - Math.min(0.9f, store.smoothing / 100f);
        steerOut += alpha * (target - steerOut);
        if (editMode) steerOut = 0;
        pad.setAxis(HidGamepad.AXIS_STEER, steerOut);

        if (editMode) return;

        // ---- buttons / pedals / hat
        int mask = 0;
        int hat = HidGamepad.HAT_CENTER;
        float[] ax = new float[HidGamepad.AXIS_COUNT];
        boolean[] used = new boolean[HidGamepad.AXIS_COUNT];
        for (Widget g : widgets) {
            switch (g.type) {
                case Widget.BUTTON:
                    if ((g.toggle ? g.latched : g.pressed) && g.button >= 1 && g.button <= 32) mask |= 1 << (g.button - 1);
                    break;
                case Widget.PEDAL: {
                    float v = g.value * 2 - 1;
                    ax[g.axis] = used[g.axis] ? Math.max(ax[g.axis], v) : v;
                    used[g.axis] = true;
                    break;
                }
                case Widget.SLIDER:
                    if (!g.pressed && g.springBack) g.value *= 0.7f;
                    if (Math.abs(g.value) < 0.01f && !g.pressed && g.springBack) g.value = 0;
                    ax[g.axis] = g.value;
                    used[g.axis] = true;
                    break;
                case Widget.DPAD:
                    if (g.hat != HidGamepad.HAT_CENTER) hat = g.hat;
                    break;
            }
        }
        for (int i = 1; i < HidGamepad.AXIS_COUNT; i++) if (used[i]) pad.setAxis(i, ax[i]);
        for (int b = 1; b <= 32; b++) pad.setButton(b, (mask & (1 << (b - 1))) != 0);
        pad.setHat(hat);
    }

    // ------------------------------------------------------------------ drawing

    @Override protected void onDraw(Canvas c) {
        tick();
        int vw = getWidth(), vh = getHeight();
        if (editMode) {
            stroke.setColor(0x18FFFFFF);
            stroke.setStrokeWidth(1);
            for (int i = 1; i < 20; i++) {
                c.drawLine(vw * i / 20f, 0, vw * i / 20f, vh, stroke);
                c.drawLine(0, vh * i / 20f, vw, vh * i / 20f, stroke);
            }
        }
        for (Widget g : widgets) {
            r.set(g.x * vw, g.y * vh, (g.x + g.w) * vw, (g.y + g.h) * vh);
            switch (g.type) {
                case Widget.BUTTON: drawButton(c, g); break;
                case Widget.PEDAL: drawPedal(c, g); break;
                case Widget.WHEEL: drawWheel(c, g); break;
                case Widget.DPAD: drawDpad(c, g); break;
                case Widget.SLIDER: drawSlider(c, g); break;
            }
            if (editMode) {
                r.set(g.x * vw, g.y * vh, (g.x + g.w) * vw, (g.y + g.h) * vh);
                dash.setColor(g == selected ? 0xFFFFB020 : 0x88FFFFFF);
                c.drawRect(r, dash);
                if (g == selected) {
                    float hs = handleSize();
                    fill.setColor(0xFFFFB020);
                    c.drawRect(r.right - hs, r.bottom - hs, r.right, r.bottom, fill);
                    text.setTextSize(11 * dp);
                    text.setColor(0xFF000000);
                    c.drawText("⇲", r.right - hs / 2, r.bottom - hs / 2 + 4 * dp, text);
                    text.setColor(0xFFFFFFFF);
                }
            }
        }
        if (editMode && widgets.isEmpty()) {
            text.setTextSize(18 * dp);
            c.drawText("＋ Add se control jodo", vw / 2f, vh / 2f, text);
        }
        postInvalidateOnAnimation();
    }

    private float handleSize() { return 26 * dp; }

    private static int shade(int color, float f) {
        int a = color >>> 24, rr = (color >> 16) & 255, gg = (color >> 8) & 255, bb = color & 255;
        rr = Math.min(255, (int) (rr * f)); gg = Math.min(255, (int) (gg * f)); bb = Math.min(255, (int) (bb * f));
        return (a << 24) | (rr << 16) | (gg << 8) | bb;
    }

    private int col(Widget g) { return Widget.COLORS[Math.max(0, Math.min(Widget.COLORS.length - 1, g.color))]; }

    private void fitText(String s, float maxW, float maxH) {
        float size = Math.min(maxH, 22 * dp);
        text.setTextSize(size);
        float w = text.measureText(s);
        if (w > maxW && w > 0) text.setTextSize(Math.max(8 * dp, size * maxW / w));
    }

    private void drawButton(Canvas c, Widget g) {
        boolean on = g.toggle ? g.latched : g.pressed;
        int base = col(g);
        float rad = Math.min(r.width(), r.height()) * 0.18f;
        fill.setColor(on ? shade(base, 1.7f) : base);
        c.drawRoundRect(r, rad, rad, fill);
        stroke.setStrokeWidth(2 * dp);
        stroke.setColor(on ? 0xFFFFFFFF : shade(base, 1.4f));
        c.drawRoundRect(r, rad, rad, stroke);
        fitText(g.label, r.width() * 0.88f, r.height() * 0.32f);
        text.setColor(0xFFFFFFFF);
        c.drawText(g.label, r.centerX(), r.centerY() + text.getTextSize() * 0.35f, text);
        text.setTextSize(Math.min(10 * dp, r.height() * 0.2f));
        text.setColor(0x99FFFFFF);
        c.drawText("B" + g.button, r.left + 14 * dp, r.top + 12 * dp, text);
        if (g.toggle) {
            fill.setColor(g.latched ? 0xFF7CFF7C : 0x55FFFFFF);
            c.drawCircle(r.right - 9 * dp, r.top + 9 * dp, 4 * dp, fill);
        }
        text.setColor(0xFFFFFFFF);
    }

    private void drawPedal(Canvas c, Widget g) {
        int base = col(g);
        float rad = Math.min(r.width(), r.height()) * 0.12f;
        fill.setColor(0xFF1A1D23);
        c.drawRoundRect(r, rad, rad, fill);
        // fill level
        float top = r.bottom - r.height() * g.value;
        c.save();
        c.clipRect(r.left, top, r.right, r.bottom);
        fill.setColor(base);
        c.drawRoundRect(r, rad, rad, fill);
        c.restore();
        // ribs
        stroke.setColor(0x33FFFFFF);
        stroke.setStrokeWidth(3 * dp);
        for (int i = 1; i < 8; i++) {
            float y = r.top + r.height() * i / 8f;
            c.drawLine(r.left + r.width() * 0.2f, y, r.right - r.width() * 0.2f, y, stroke);
        }
        stroke.setStrokeWidth(2 * dp);
        stroke.setColor(g.value > 0 ? 0xFFFFFFFF : shade(base, 1.3f));
        c.drawRoundRect(r, rad, rad, stroke);
        fitText(g.label, r.width() * 0.85f, r.width() * 0.25f);
        c.drawText(g.label, r.centerX(), r.top + text.getTextSize() + 6 * dp, text);
        text.setTextSize(12 * dp);
        c.drawText(Math.round(g.value * 100) + "%", r.centerX(), r.bottom - 10 * dp, text);
    }

    private void drawWheel(Canvas c, Widget g) {
        float cx = r.centerX(), cy = r.centerY();
        float rad = Math.min(r.width(), r.height()) * 0.46f;
        float shown = steerOut * Math.max(10, store.steerRange);
        if (!store.tiltSteering) shown = wheelDeg;
        c.save();
        c.rotate(shown, cx, cy);
        stroke.setColor(0xFF2B2F38);
        stroke.setStrokeWidth(rad * 0.2f);
        c.drawCircle(cx, cy, rad * 0.9f, stroke);
        stroke.setColor(0xFF4A505C);
        stroke.setStrokeWidth(rad * 0.06f);
        c.drawCircle(cx, cy, rad * 0.99f, stroke);
        // spokes
        stroke.setColor(0xFF3A3F4A);
        stroke.setStrokeWidth(rad * 0.14f);
        c.drawLine(cx - rad * 0.8f, cy, cx + rad * 0.8f, cy, stroke);
        c.drawLine(cx, cy, cx, cy + rad * 0.8f, stroke);
        fill.setColor(0xFF20242B);
        c.drawCircle(cx, cy, rad * 0.28f, fill);
        // top marker
        stroke.setColor(0xFFFFB020);
        stroke.setStrokeWidth(rad * 0.2f);
        c.drawArc(cx - rad * 0.9f, cy - rad * 0.9f, cx + rad * 0.9f, cy + rad * 0.9f, -95, 10, false, stroke);
        c.restore();
        text.setTextSize(rad * 0.16f);
        text.setColor(0xFFFFB020);
        c.drawText(Math.round(steerOut * 100) + "%", cx, cy + rad * 0.06f, text);
        text.setTextSize(Math.max(9 * dp, rad * 0.09f));
        text.setColor(0x99FFFFFF);
        c.drawText(store.tiltSteering ? "TILT" : "TOUCH", cx, cy + rad * 0.2f, text);
        text.setColor(0xFFFFFFFF);
    }

    private void drawDpad(Canvas c, Widget g) {
        float cx = r.centerX(), cy = r.centerY();
        float rad = Math.min(r.width(), r.height()) * 0.48f;
        fill.setColor(col(g));
        c.drawCircle(cx, cy, rad, fill);
        String[] arrows = {"▲", "▶", "▼", "◀"};
        for (int i = 0; i < 4; i++) {
            int hatDir = i * 2;
            boolean act = g.hat != HidGamepad.HAT_CENTER &&
                    (g.hat == hatDir || g.hat == (hatDir + 1) % 8 || g.hat == (hatDir + 7) % 8);
            double ang = Math.toRadians(-90 + i * 90);
            float ax = cx + (float) Math.cos(ang) * rad * 0.62f, ay = cy + (float) Math.sin(ang) * rad * 0.62f;
            if (act) { fill.setColor(0xFFFFB020); c.drawCircle(ax, ay, rad * 0.3f, fill); }
            text.setTextSize(rad * 0.32f);
            c.drawText(arrows[i], ax, ay + rad * 0.11f, text);
        }
        if (!g.label.isEmpty()) {
            fitText(g.label, rad, rad * 0.2f);
            c.drawText(g.label, cx, cy + text.getTextSize() * 0.35f, text);
        }
    }

    private void drawSlider(Canvas c, Widget g) {
        boolean horiz = r.width() >= r.height();
        float rad = Math.min(r.width(), r.height()) * 0.5f;
        fill.setColor(0xFF1A1D23);
        c.drawRoundRect(r, rad, rad, fill);
        float kx = horiz ? r.centerX() + g.value * (r.width() / 2 - rad) : r.centerX();
        float ky = horiz ? r.centerY() : r.centerY() - g.value * (r.height() / 2 - rad);
        fill.setColor(col(g) == Widget.COLORS[0] ? 0xFF5A6170 : col(g));
        c.drawCircle(kx, ky, rad * 0.85f, fill);
        stroke.setColor(0x55FFFFFF);
        stroke.setStrokeWidth(2 * dp);
        c.drawRoundRect(r, rad, rad, stroke);
        fitText(g.label, Math.max(r.width(), r.height()) * 0.5f, rad * 0.6f);
        c.drawText(g.label, r.centerX(), r.centerY() + text.getTextSize() * 0.35f, text);
    }

    // ------------------------------------------------------------------ touch

    @Override public boolean onTouchEvent(MotionEvent e) {
        return editMode ? editTouch(e) : playTouch(e);
    }

    private Widget hit(float x, float y) {
        for (int i = widgets.size() - 1; i >= 0; i--) {
            Widget g = widgets.get(i);
            if (g.contains(x, y, getWidth(), getHeight())) return g;
        }
        return null;
    }

    private boolean playTouch(MotionEvent e) {
        int act = e.getActionMasked();
        switch (act) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN: {
                int idx = e.getActionIndex();
                int id = e.getPointerId(idx);
                float x = e.getX(idx), y = e.getY(idx);
                Widget g = hit(x, y);
                if (g == null) break;
                touchOwner.put(id, g);
                press(g, id, x, y);
                break;
            }
            case MotionEvent.ACTION_MOVE:
                for (int i = 0; i < e.getPointerCount(); i++) {
                    int id = e.getPointerId(i);
                    Widget g = touchOwner.get(id);
                    if (g != null) drag(g, id, e.getX(i), e.getY(i));
                }
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP:
            case MotionEvent.ACTION_CANCEL: {
                if (act == MotionEvent.ACTION_CANCEL) {
                    for (int i = 0; i < touchOwner.size(); i++) release(touchOwner.valueAt(i), touchOwner.keyAt(i));
                    touchOwner.clear();
                    break;
                }
                int id = e.getPointerId(e.getActionIndex());
                Widget g = touchOwner.get(id);
                if (g != null) { release(g, id); touchOwner.remove(id); }
                break;
            }
        }
        return true;
    }

    private void buzz() {
        if (store.haptics) performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY,
                HapticFeedbackConstants.FLAG_IGNORE_GLOBAL_SETTING);
    }

    private void press(Widget g, int id, float x, float y) {
        switch (g.type) {
            case Widget.BUTTON:
                g.pressed = true;
                if (g.toggle) g.latched = !g.latched;
                buzz();
                break;
            case Widget.WHEEL:
                if (!store.tiltSteering) wheelTouch.put(id, new float[]{fingerAngle(g, x, y)});
                break;
            default:
                g.pressed = true;
                drag(g, id, x, y);
                if (g.type == Widget.DPAD || g.type == Widget.PEDAL) buzz();
        }
    }

    private float fingerAngle(Widget g, float x, float y) {
        float cx = (g.x + g.w / 2) * getWidth(), cy = (g.y + g.h / 2) * getHeight();
        return (float) Math.toDegrees(Math.atan2(y - cy, x - cx));
    }

    private void drag(Widget g, int id, float x, float y) {
        int vw = getWidth(), vh = getHeight();
        float left = g.x * vw, top = g.y * vh, w = g.w * vw, h = g.h * vh;
        switch (g.type) {
            case Widget.PEDAL:
                g.value = g.digital ? 1f : clamp01((top + h - y) / (h * 0.85f));
                break;
            case Widget.SLIDER:
                if (w >= h) g.value = clamp((x - left - w / 2) / (w / 2 - h / 2), -1, 1);
                else g.value = clamp((top + h / 2 - y) / (h / 2 - w / 2), -1, 1);
                break;
            case Widget.DPAD: {
                float dx = x - (left + w / 2), dy = y - (top + h / 2);
                float rad = Math.min(w, h) * 0.5f;
                int old = g.hat;
                if (Math.hypot(dx, dy) < rad * 0.22f) g.hat = HidGamepad.HAT_CENTER;
                else {
                    double ang = Math.toDegrees(Math.atan2(dx, -dy)); // 0 = up, clockwise
                    if (ang < 0) ang += 360;
                    g.hat = (int) Math.round(ang / 45.0) % 8;
                }
                if (old != g.hat && g.hat != HidGamepad.HAT_CENTER && old != HidGamepad.HAT_CENTER) buzz();
                break;
            }
            case Widget.WHEEL: {
                float[] st = wheelTouch.get(id);
                if (st == null) break;
                float a = fingerAngle(g, x, y);
                float d = a - st[0];
                while (d > 180) d -= 360;
                while (d < -180) d += 360;
                st[0] = a;
                float lim = Math.max(10, store.steerRange);
                wheelDeg = clamp(wheelDeg + d, -lim, lim);
                break;
            }
        }
    }

    private void release(Widget g, int id) {
        g.pressed = false;
        switch (g.type) {
            case Widget.PEDAL: g.value = 0; break;
            case Widget.DPAD: g.hat = HidGamepad.HAT_CENTER; break;
            case Widget.WHEEL: wheelTouch.remove(id); break;
        }
    }

    private static float clamp01(float v) { return clamp(v, 0, 1); }
    private static float clamp(float v, float lo, float hi) { return Math.max(lo, Math.min(hi, v)); }

    private static float snap(float v) { return Math.round(v * 200f) / 200f; }

    private boolean editTouch(MotionEvent e) {
        int vw = getWidth(), vh = getHeight();
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN: {
                float x = e.getX(), y = e.getY();
                editPointer = e.getPointerId(0);
                downX = x; downY = y; downTime = System.currentTimeMillis(); moved = false;
                resizing = false;
                if (selected != null) {
                    float hs = handleSize() * 1.4f;
                    float rx = (selected.x + selected.w) * vw, ry = (selected.y + selected.h) * vh;
                    if (x > rx - hs && x < rx + hs * 0.4f && y > ry - hs && y < ry + hs * 0.4f) resizing = true;
                }
                if (!resizing) selected = hit(x, y);
                if (selected != null) {
                    startX = selected.x; startY = selected.y; startW = selected.w; startH = selected.h;
                }
                invalidate();
                break;
            }
            case MotionEvent.ACTION_MOVE: {
                int idx = e.findPointerIndex(editPointer);
                if (idx < 0 || selected == null) break;
                float dx = (e.getX(idx) - downX) / vw, dy = (e.getY(idx) - downY) / vh;
                if (Math.hypot(e.getX(idx) - downX, e.getY(idx) - downY) > 8 * dp) moved = true;
                if (!moved) break;
                if (resizing) {
                    selected.w = clamp(snap(startW + dx), 0.04f, 1f - selected.x);
                    selected.h = clamp(snap(startH + dy), 0.05f, 1f - selected.y);
                } else {
                    selected.x = clamp(snap(startX + dx), 0, 1f - selected.w);
                    selected.y = clamp(snap(startY + dy), 0, 1f - selected.h);
                }
                break;
            }
            case MotionEvent.ACTION_UP:
                if (selected != null) {
                    if (!moved && !resizing && System.currentTimeMillis() - downTime < 400 && listener != null)
                        listener.onWidgetEdit(selected);
                    else if (moved && listener != null) listener.onLayoutChanged();
                }
                editPointer = -1;
                break;
            case MotionEvent.ACTION_CANCEL:
                editPointer = -1;
                break;
        }
        return true;
    }
}
