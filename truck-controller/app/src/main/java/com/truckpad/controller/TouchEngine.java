package com.truckpad.controller;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.annotation.TargetApi;
import android.graphics.Path;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;

/**
 * Holds / moves / lifts several virtual fingers on the game phone's screen using
 * AccessibilityService.dispatchGesture.
 *
 * Android 8+: strokes are continued (willContinue) so fingers stay down for as long as the
 * controller button is held, and the steering finger is dragged smoothly around the wheel.
 * Android 7.x: no continuation API – fingers are re-pressed on every change (works for
 * buttons/pedals; steering should use the slider or ◀ ▶ mode there).
 */
@TargetApi(24)
public class TouchEngine {

    /** A finger that should be down. */
    public static class Want {
        public float x, y;     // where the finger should be now
        public float sx, sy;   // where a new finger should first touch down
        boolean arc;
        float cx, cy, rad, ang;

        public Want(float x, float y) { this.x = x; this.y = y; sx = x; sy = y; }

        static Want arc(float cx, float cy, float rad, float angDeg) {
            Want w = new Want(cx + rad * sin(angDeg), cy - rad * cos(angDeg));
            w.arc = true; w.cx = cx; w.cy = cy; w.rad = rad; w.ang = angDeg;
            w.sx = cx; w.sy = cy - rad; // grab the wheel at the top
            return w;
        }
    }

    private static float sin(float deg) { return (float) Math.sin(Math.toRadians(deg)); }
    private static float cos(float deg) { return (float) Math.cos(Math.toRadians(deg)); }

    private static class Ptr {
        GestureDescription.StrokeDescription sd;
        float x, y, ang;
    }

    private static final long SEG_MS = 12;

    private final AccessibilityService svc;
    private final Handler main = new Handler(Looper.getMainLooper());
    private Map<String, Want> want = new HashMap<>();
    private Map<String, Ptr> active = new HashMap<>();
    private Map<String, Ptr> pending;
    private boolean busy, enabled = true;
    private int screenW = 10000, screenH = 10000;
    private float liftX = 1, liftY = 1; // harmless point (our own bubble) used to lift fingers on Android 7

    public TouchEngine(AccessibilityService svc) { this.svc = svc; }

    public void setScreen(int w, int h) { screenW = w; screenH = h; }
    public void setLiftPoint(float x, float y) { liftX = x; liftY = y; }

    public void setEnabled(boolean e) {
        enabled = e;
        if (!e) setWanted(new HashMap<>());
    }

    public void releaseAll() { setWanted(new HashMap<>()); }

    public void setWanted(Map<String, Want> w) {
        want = enabled ? w : new HashMap<>();
        if (!busy) dispatch();
    }

    private float cx(float v) { return Math.max(0, Math.min(screenW - 1, v)); }
    private float cy(float v) { return Math.max(0, Math.min(screenH - 1, v)); }

    private Path point(float x, float y) {
        Path p = new Path();
        p.moveTo(cx(x), cy(y));
        return p;
    }

    private void dispatch() {
        if (Build.VERSION.SDK_INT >= 26) dispatchContinuous();
        else dispatchLegacy();
    }

    // ------------------------------------------------------------------ Android 8+

    @TargetApi(26)
    private void dispatchContinuous() {
        GestureDescription.Builder b = new GestureDescription.Builder();
        Map<String, Ptr> next = new HashMap<>();
        int max = GestureDescription.getMaxStrokeCount();
        int count = 0;
        boolean changed = false;

        // existing fingers: continue (maybe move) or lift
        for (Map.Entry<String, Ptr> e : active.entrySet()) {
            Ptr p = e.getValue();
            Want w = want.get(e.getKey());
            if (w == null) {
                b.addStroke(p.sd.continueStroke(point(p.x, p.y), 0, SEG_MS, false));
                changed = true;
            } else {
                Path path = point(p.x, p.y);
                Ptr np = new Ptr();
                if (Math.abs(p.x - w.x) > 0.5f || Math.abs(p.y - w.y) > 0.5f) {
                    changed = true;
                    if (w.arc) {
                        // walk around the wheel in small steps so the game sees a rotation
                        float a0 = p.ang, a1 = w.ang;
                        int steps = Math.max(1, (int) Math.ceil(Math.abs(a1 - a0) / 10f));
                        for (int i = 1; i < steps; i++) {
                            float a = a0 + (a1 - a0) * i / steps;
                            path.lineTo(cx(w.cx + w.rad * sin(a)), cy(w.cy - w.rad * cos(a)));
                        }
                    }
                    path.lineTo(cx(w.x), cy(w.y));
                    np.x = cx(w.x); np.y = cy(w.y); np.ang = w.ang;
                } else {
                    np.x = p.x; np.y = p.y; np.ang = p.ang;
                }
                np.sd = p.sd.continueStroke(path, 0, SEG_MS, true);
                b.addStroke(np.sd);
                next.put(e.getKey(), np);
            }
            count++;
        }
        // new fingers
        for (Map.Entry<String, Want> e : want.entrySet()) {
            if (active.containsKey(e.getKey())) continue;
            if (count >= max) break;
            Want w = e.getValue();
            Ptr np = new Ptr();
            np.x = cx(w.sx); np.y = cy(w.sy); np.ang = 0;
            np.sd = new GestureDescription.StrokeDescription(point(np.x, np.y), 0, SEG_MS, true);
            b.addStroke(np.sd);
            next.put(e.getKey(), np);
            count++;
            changed = true;
        }
        if (!changed) return;
        pending = next;
        busy = true;
        boolean ok;
        try {
            ok = svc.dispatchGesture(b.build(), callback, main);
        } catch (Exception ex) {
            ok = false;
        }
        if (!ok) { busy = false; active = new HashMap<>(); pending = null; }
    }

    private final AccessibilityService.GestureResultCallback callback = new AccessibilityService.GestureResultCallback() {
        @Override public void onCompleted(GestureDescription g) {
            busy = false;
            if (pending != null) active = pending;
            pending = null;
            dispatch(); // apply whatever changed meanwhile (no-op if nothing did)
        }

        @Override public void onCancelled(GestureDescription g) {
            busy = false;
            pending = null;
            active = new HashMap<>(); // the system lifted every finger
            if (!want.isEmpty()) main.postDelayed(TouchEngine.this::dispatch, 16);
        }
    };

    // ------------------------------------------------------------------ Android 7.x

    private Map<String, Want> legacyHeld = new HashMap<>();
    private final Runnable legacyRefresh = this::dispatchLegacyForce;

    private void dispatchLegacy() {
        if (sameKeys(want, legacyHeld)) return;
        dispatchLegacyForce();
    }

    private void dispatchLegacyForce() {
        main.removeCallbacks(legacyRefresh);
        GestureDescription.Builder b = new GestureDescription.Builder();
        int max = GestureDescription.getMaxStrokeCount();
        long dur = Math.min(GestureDescription.getMaxGestureDuration(), 30000);
        int n = 0;
        Map<String, Want> held = new HashMap<>();
        for (Iterator<Map.Entry<String, Want>> it = want.entrySet().iterator(); it.hasNext() && n < max; n++) {
            Map.Entry<String, Want> e = it.next();
            b.addStroke(new GestureDescription.StrokeDescription(point(e.getValue().x, e.getValue().y), 0, dur));
            held.put(e.getKey(), e.getValue());
        }
        if (n == 0) {
            if (legacyHeld.isEmpty()) return;
            // a new short gesture cancels (lifts) the held one
            b.addStroke(new GestureDescription.StrokeDescription(point(liftX, liftY), 0, 1));
        }
        legacyHeld = held;
        try { svc.dispatchGesture(b.build(), null, main); } catch (Exception ignored) { }
        if (n > 0) main.postDelayed(legacyRefresh, dur - 200);
    }

    private static boolean sameKeys(Map<String, Want> a, Map<String, Want> b) {
        if (a.size() != b.size()) return false;
        for (Map.Entry<String, Want> e : a.entrySet()) {
            Want o = b.get(e.getKey());
            if (o == null || Math.abs(o.x - e.getValue().x) > 8 || Math.abs(o.y - e.getValue().y) > 8) return false;
        }
        return true;
    }
}
