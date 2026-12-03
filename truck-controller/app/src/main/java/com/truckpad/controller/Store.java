package com.truckpad.controller;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;

import java.util.ArrayList;
import java.util.List;

/** Saves layouts (3 profiles) and steering settings. */
public class Store {
    public static final int PROFILES = 3;

    private final SharedPreferences sp;

    // steering / feel settings
    public boolean tiltSteering = true;  // false = touch wheel
    public int steerRange = 90;          // degrees of phone tilt (or wheel turn) for full lock
    public int deadzone = 2;             // % of range
    public int sensitivity = 50;         // 0 = soft centre (curve), 50 = linear, 100 = sharp centre
    public int smoothing = 30;           // 0..90 %
    public boolean invert;
    public boolean haptics = true;
    public boolean autoCenter = true;    // touch wheel returns to centre
    public float centerOffset;           // tilt calibration (radians)
    public int profile;
    public int mode;                     // Gamepad.MODE_HID / MODE_SPP
    public String lastDevice = "";

    public Store(Context c) {
        sp = c.getSharedPreferences("truckpad", Context.MODE_PRIVATE);
        tiltSteering = sp.getBoolean("tilt", true);
        steerRange = sp.getInt("range", 90);
        deadzone = sp.getInt("dz", 2);
        sensitivity = sp.getInt("sens", 50);
        smoothing = sp.getInt("smooth", 30);
        invert = sp.getBoolean("inv", false);
        haptics = sp.getBoolean("hap", true);
        autoCenter = sp.getBoolean("ac", true);
        centerOffset = sp.getFloat("center", 0f);
        profile = sp.getInt("profile", 0);
        lastDevice = sp.getString("lastDev", "");
        mode = sp.getInt("mode", Gamepad.MODE_SPP);
        if (!Gamepad.hidSupported()) mode = Gamepad.MODE_SPP;
    }

    public void saveSettings() {
        sp.edit().putBoolean("tilt", tiltSteering).putInt("range", steerRange).putInt("dz", deadzone)
                .putInt("sens", sensitivity).putInt("smooth", smoothing).putBoolean("inv", invert)
                .putBoolean("hap", haptics).putBoolean("ac", autoCenter).putFloat("center", centerOffset)
                .putInt("profile", profile).putString("lastDev", lastDevice).putInt("mode", mode).apply();
    }

    public List<Widget> loadLayout(int p) {
        String s = sp.getString("layout" + p, null);
        if (s != null) {
            try {
                JSONArray a = new JSONArray(s);
                List<Widget> list = new ArrayList<>();
                for (int i = 0; i < a.length(); i++) list.add(Widget.fromJson(a.getJSONObject(i)));
                return list;
            } catch (JSONException ignored) { }
        }
        return defaultLayout();
    }

    public void saveLayout(int p, List<Widget> list) {
        JSONArray a = new JSONArray();
        try { for (Widget g : list) a.put(g.toJson()); } catch (JSONException ignored) { }
        sp.edit().putString("layout" + p, a.toString()).apply();
    }

    public String exportLayout(List<Widget> list) {
        JSONArray a = new JSONArray();
        try { for (Widget g : list) a.put(g.toJson()); } catch (JSONException ignored) { }
        return a.toString();
    }

    public static List<Widget> parseLayout(String s) throws JSONException {
        JSONArray a = new JSONArray(s.trim());
        List<Widget> list = new ArrayList<>();
        for (int i = 0; i < a.length(); i++) list.add(Widget.fromJson(a.getJSONObject(i)));
        return list;
    }

    /**
     * Default truck layout. Button numbers are what ETS2 / ATS will see
     * (bind them in Options → Controls). Numbers are listed in the README.
     */
    public static List<Widget> defaultLayout() {
        List<Widget> l = new ArrayList<>();
        // top row
        String[] top = {"◀ Indicator", "Hazard", "Indicator ▶", "Lights", "High beam", "Horn", "Air horn", "Wipers"};
        int[] topBtn = {1, 2, 3, 4, 5, 6, 7, 8};
        int[] topCol = {3, 6, 3, 4, 4, 0, 0, 7};
        float bw = 0.96f / top.length;
        for (int i = 0; i < top.length; i++)
            l.add(Widget.button(top[i], topBtn[i], 0.02f + i * bw + 0.004f, 0.02f, bw - 0.008f, 0.15f, topCol[i]));

        // left: brake pedal + gear / brakes
        Widget brake = Widget.of(Widget.PEDAL, "BRAKE", 0.02f, 0.22f, 0.12f, 0.75f);
        brake.axis = Gamepad.AXIS_BRAKE; brake.color = 2; l.add(brake);
        l.add(Widget.button("Gear +", 9, 0.155f, 0.22f, 0.15f, 0.17f, 1));
        l.add(Widget.button("Gear −", 10, 0.155f, 0.41f, 0.15f, 0.17f, 2));
        l.add(Widget.button("Park brake", 11, 0.155f, 0.60f, 0.15f, 0.17f, 6));
        l.add(Widget.button("Retarder", 12, 0.155f, 0.79f, 0.15f, 0.18f, 5));

        // centre wheel (shows tilt, or touch-to-steer)
        l.add(Widget.of(Widget.WHEEL, "", 0.32f, 0.20f, 0.36f, 0.78f));

        // right: buttons + throttle
        l.add(Widget.button("Engine", 13, 0.695f, 0.22f, 0.145f, 0.17f, 6));
        l.add(Widget.button("Cruise", 14, 0.695f, 0.41f, 0.145f, 0.17f, 4));
        l.add(Widget.button("Camera", 15, 0.695f, 0.60f, 0.145f, 0.17f, 0));
        l.add(Widget.button("Trailer", 16, 0.695f, 0.79f, 0.145f, 0.18f, 7));
        Widget gas = Widget.of(Widget.PEDAL, "GAS", 0.855f, 0.22f, 0.125f, 0.75f);
        gas.axis = Gamepad.AXIS_THROTTLE; gas.color = 1; l.add(gas);
        return l;
    }
}
