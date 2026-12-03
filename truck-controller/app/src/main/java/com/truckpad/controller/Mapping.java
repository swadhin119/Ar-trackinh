package com.truckpad.controller;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Game-phone side: which controller input touches which point of the game screen.
 * Positions are fractions of the real display size (landscape).
 */
public class Mapping {

    public static final int SRC_BUTTON = 0, SRC_PEDAL = 1, SRC_HAT = 2,
            SRC_WHEEL = 3, SRC_SLIDER = 4, SRC_STEER_LEFT = 5, SRC_STEER_RIGHT = 6;

    public static final String[] DEFAULT_BUTTON_NAMES = {
            "◀ Indicator", "Hazard", "Indicator ▶", "Lights", "High beam", "Horn", "Air horn", "Wipers",
            "Gear +", "Gear −", "Park brake", "Retarder", "Engine", "Cruise", "Camera", "Trailer"};
    static final String[] HAT_NAMES = {"D-pad ▲", "D-pad ▶", "D-pad ▼", "D-pad ◀"};

    public static class Target {
        public int src;
        public int n;            // button number / axis / hat direction
        public float x, y;       // centre (fraction of screen)
        public float r = 0.09f;  // wheel / slider radius (fraction of screen width)
        public int deg = 180;    // wheel: on-screen rotation for full lock

        public String label() {
            switch (src) {
                case SRC_BUTTON:
                    return "B" + n + (n >= 1 && n <= DEFAULT_BUTTON_NAMES.length ? " " + DEFAULT_BUTTON_NAMES[n - 1] : "");
                case SRC_PEDAL:
                    return n == Gamepad.AXIS_THROTTLE ? "GAS" : n == Gamepad.AXIS_BRAKE ? "BRAKE"
                            : n == Gamepad.AXIS_CLUTCH ? "CLUTCH" : Gamepad.AXIS_NAMES[n];
                case SRC_HAT: return HAT_NAMES[n & 3];
                case SRC_WHEEL: return "Steering wheel";
                case SRC_SLIDER: return "Steering slider";
                case SRC_STEER_LEFT: return "Steer ◀";
                case SRC_STEER_RIGHT: return "Steer ▶";
            }
            return "?";
        }

        boolean isArea() { return src == SRC_WHEEL || src == SRC_SLIDER; }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("s", src); o.put("n", n); o.put("x", x); o.put("y", y); o.put("r", r); o.put("d", deg);
            return o;
        }

        static Target fromJson(JSONObject o) {
            Target t = new Target();
            t.src = o.optInt("s"); t.n = o.optInt("n");
            t.x = (float) o.optDouble("x", 0.5); t.y = (float) o.optDouble("y", 0.5);
            t.r = (float) o.optDouble("r", 0.09); t.deg = o.optInt("d", 180);
            return t;
        }
    }

    /** Latest input received from the controller phone. */
    public static class Input {
        public int buttons;
        public int hat = Gamepad.HAT_CENTER;
        public final float[] axes = new float[Gamepad.AXIS_COUNT];

        public static Input parse(byte[] f, int off) {
            Input in = new Input();
            in.buttons = (f[off] & 0xFF) | (f[off + 1] & 0xFF) << 8 | (f[off + 2] & 0xFF) << 16 | (f[off + 3] & 0xFF) << 24;
            in.hat = f[off + 4] & 0x0F;
            for (int i = 0; i < Gamepad.AXIS_COUNT; i++) {
                short v = (short) ((f[off + 5 + i * 2] & 0xFF) | (f[off + 6 + i * 2] << 8));
                in.axes[i] = Math.max(-1f, v / 32767f);
            }
            return in;
        }

        public String describe() {
            StringBuilder sb = new StringBuilder();
            sb.append("Steer ").append(Math.round(axes[0] * 100)).append("%  Gas ")
                    .append(Math.round((axes[1] + 1) * 50)).append("%  Brake ")
                    .append(Math.round((axes[2] + 1) * 50)).append("%  Clutch ")
                    .append(Math.round((axes[3] + 1) * 50)).append("%\nButtons:");
            boolean any = false;
            for (int i = 0; i < 32; i++) if ((buttons & (1 << i)) != 0) { sb.append(" B").append(i + 1); any = true; }
            if (!any) sb.append(" –");
            if (hat != Gamepad.HAT_CENTER) sb.append("  D-pad ").append(hat);
            return sb.toString();
        }
    }

    // ------------------------------------------------------------------ storage

    public final List<Target> targets = new ArrayList<>();
    private final SharedPreferences sp;

    public Mapping(Context c) {
        sp = c.getSharedPreferences("truckpad_rx", Context.MODE_PRIVATE);
        load();
    }

    public void load() {
        targets.clear();
        String s = sp.getString("map", null);
        if (s != null) {
            try {
                JSONArray a = new JSONArray(s);
                for (int i = 0; i < a.length(); i++) targets.add(Target.fromJson(a.getJSONObject(i)));
                return;
            } catch (JSONException ignored) { }
        }
        targets.addAll(defaults());
    }

    public void save() {
        JSONArray a = new JSONArray();
        try { for (Target t : targets) a.put(t.toJson()); } catch (JSONException ignored) { }
        sp.edit().putString("map", a.toString()).apply();
    }

    static Target t(int src, int n, float x, float y) {
        Target t = new Target();
        t.src = src; t.n = n; t.x = x; t.y = y;
        return t;
    }

    /** Rough starting positions – drag them onto the game's controls in the editor. */
    public static List<Target> defaults() {
        List<Target> l = new ArrayList<>();
        Target w = t(SRC_WHEEL, 0, 0.15f, 0.70f);
        w.r = 0.10f; w.deg = 180;
        l.add(w);
        l.add(t(SRC_PEDAL, Gamepad.AXIS_THROTTLE, 0.94f, 0.78f));
        l.add(t(SRC_PEDAL, Gamepad.AXIS_BRAKE, 0.84f, 0.80f));
        l.add(t(SRC_BUTTON, 1, 0.38f, 0.10f));
        l.add(t(SRC_BUTTON, 3, 0.62f, 0.10f));
        l.add(t(SRC_BUTTON, 4, 0.45f, 0.10f));
        l.add(t(SRC_BUTTON, 6, 0.55f, 0.10f));
        l.add(t(SRC_BUTTON, 9, 0.75f, 0.55f));
        l.add(t(SRC_BUTTON, 10, 0.75f, 0.72f));
        l.add(t(SRC_BUTTON, 11, 0.66f, 0.85f));
        l.add(t(SRC_BUTTON, 15, 0.95f, 0.12f));
        return l;
    }

    // ------------------------------------------------------------------ input -> touches

    private static final float STEER_DEAD = 0.03f;

    /** Points that should be held down right now, keyed by target index. */
    public Map<String, TouchEngine.Want> compute(Input in, int w, int h) {
        Map<String, TouchEngine.Want> out = new HashMap<>();
        float steer = in.axes[Gamepad.AXIS_STEER];
        for (int i = 0; i < targets.size(); i++) {
            Target t = targets.get(i);
            float px = t.x * w, py = t.y * h;
            boolean on = false;
            TouchEngine.Want want = null;
            switch (t.src) {
                case SRC_BUTTON:
                    on = t.n >= 1 && t.n <= 32 && (in.buttons & (1 << (t.n - 1))) != 0;
                    break;
                case SRC_PEDAL:
                    on = t.n > 0 && t.n < Gamepad.AXIS_COUNT && (in.axes[t.n] + 1) / 2 > 0.08f;
                    break;
                case SRC_HAT: {
                    int hd = in.hat;
                    if (hd <= 7) {
                        int dir = t.n & 3, c = dir * 2;
                        on = hd == c || hd == (c + 1) % 8 || hd == (c + 7) % 8;
                    }
                    break;
                }
                case SRC_STEER_LEFT: on = steer < -0.3f; break;
                case SRC_STEER_RIGHT: on = steer > 0.3f; break;
                case SRC_WHEEL:
                    if (Math.abs(steer) > STEER_DEAD) {
                        float rad = t.r * w;
                        float ang = steer * t.deg;
                        want = TouchEngine.Want.arc(px, py, rad, ang);
                    }
                    break;
                case SRC_SLIDER:
                    if (Math.abs(steer) > STEER_DEAD) {
                        want = new TouchEngine.Want(px + steer * t.r * w, py);
                        want.sx = px; want.sy = py;
                    }
                    break;
            }
            if (on) want = new TouchEngine.Want(px, py);
            if (want != null) out.put("t" + i, clamp(want, w, h));
        }
        return out;
    }

    private static TouchEngine.Want clamp(TouchEngine.Want v, int w, int h) {
        v.x = Math.max(0, Math.min(w - 1, v.x));
        v.y = Math.max(0, Math.min(h - 1, v.y));
        v.sx = Math.max(0, Math.min(w - 1, v.sx));
        v.sy = Math.max(0, Math.min(h - 1, v.sy));
        return v;
    }
}
