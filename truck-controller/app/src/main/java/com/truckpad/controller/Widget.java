package com.truckpad.controller;

import org.json.JSONException;
import org.json.JSONObject;

/** One control on the screen. Position/size are fractions (0..1) of the controller area. */
public class Widget {
    public static final int BUTTON = 0, PEDAL = 1, WHEEL = 2, DPAD = 3, SLIDER = 4;
    public static final String[] TYPE_NAMES = {"Button", "Pedal (analog)", "Steering wheel", "D-pad / Hat", "Slider (axis)"};

    public static final int[] COLORS = {
            0xFF3A4150, 0xFF2E7D32, 0xFFC62828, 0xFFF9A825, 0xFF1565C0, 0xFF6A1B9A, 0xFFEF6C00, 0xFF00838F};
    public static final String[] COLOR_NAMES = {"Grey", "Green", "Red", "Yellow", "Blue", "Purple", "Orange", "Teal"};

    public int type;
    public float x, y, w, h;
    public String label = "";
    public int button = 1;        // BUTTON: HID button 1..32
    public boolean toggle;        // BUTTON: latch on/off instead of hold
    public int axis;              // PEDAL / SLIDER: HidGamepad.AXIS_*
    public boolean digital;       // PEDAL: full press on touch
    public boolean springBack = true; // SLIDER: return to centre on release
    public int color;             // index into COLORS

    // runtime only
    transient boolean pressed;
    transient boolean latched;
    transient float value;        // pedal 0..1, slider -1..1
    transient int hat = HidGamepad.HAT_CENTER;

    public Widget() { }

    public static Widget button(String label, int btn, float x, float y, float w, float h, int color) {
        Widget g = new Widget();
        g.type = BUTTON; g.label = label; g.button = btn; g.color = color;
        g.x = x; g.y = y; g.w = w; g.h = h;
        return g;
    }

    public static Widget of(int type, String label, float x, float y, float w, float h) {
        Widget g = new Widget();
        g.type = type; g.label = label; g.x = x; g.y = y; g.w = w; g.h = h;
        return g;
    }

    public JSONObject toJson() throws JSONException {
        JSONObject o = new JSONObject();
        o.put("t", type); o.put("x", x); o.put("y", y); o.put("w", w); o.put("h", h);
        o.put("l", label); o.put("b", button); o.put("tg", toggle); o.put("a", axis);
        o.put("d", digital); o.put("sb", springBack); o.put("c", color);
        return o;
    }

    public static Widget fromJson(JSONObject o) {
        Widget g = new Widget();
        g.type = o.optInt("t");
        g.x = (float) o.optDouble("x", 0.1); g.y = (float) o.optDouble("y", 0.1);
        g.w = (float) o.optDouble("w", 0.1); g.h = (float) o.optDouble("h", 0.1);
        g.label = o.optString("l", ""); g.button = o.optInt("b", 1); g.toggle = o.optBoolean("tg");
        g.axis = o.optInt("a"); g.digital = o.optBoolean("d"); g.springBack = o.optBoolean("sb", true);
        g.color = o.optInt("c");
        return g;
    }

    public Widget copy() {
        try { return fromJson(toJson()); } catch (JSONException e) { return this; }
    }

    public boolean contains(float px, float py, float vw, float vh) {
        return px >= x * vw && px <= (x + w) * vw && py >= y * vh && py <= (y + h) * vh;
    }
}
