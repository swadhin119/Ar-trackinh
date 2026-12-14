// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.content.SharedPreferences;

import java.util.ArrayList;
import java.util.List;

/** The user's choices for the home screen. */
final class Prefs {
    static final String NAME = "glass";
    static final String ICON_SIZE = "icon_size";      // 0 small, 1 medium, 2 large
    static final String LABELS = "labels";
    static final String DARK_GLASS = "dark_glass";
    static final String CLOCK = "clock_widget";
    static final String BATTERY_WIDGET = "battery_widget";
    static final String SMOOTH = "smooth_mode";       // fewer effects for slow tablets
    static final String DOCK = "dock";                // flattened components, '\n'-separated
    static final String DOCK_SET = "dock_set";        // whether the dock was ever filled
    static final String PALETTE = "palette";
    static final String AURORA = "aurora_background"; // built-in blue background, else the wallpaper
    static final String AURORA_MOVES = "aurora_moves";
    static final String STATUS_BAR = "custom_status_bar";
    static final String STATUS_LOOK = "status_look";
    static final String BATTERY_STYLE = "battery_style";
    static final String BATTERY_TINT = "battery_tint";
    static final String BATTERY_PERCENT = "battery_percent";
    static final String CHARGE_ANIM = "charging_animation";
    static final String ICON_GLOW = "icon_glow";

    static final int[] ICON_DP = {54, 66, 78};
    static final int MAX_DOCK = 8;

    private final SharedPreferences p;

    Prefs(Context c) {
        p = c.getSharedPreferences(NAME, Context.MODE_PRIVATE);
    }

    int iconDp() { return ICON_DP[Math.max(0, Math.min(ICON_DP.length - 1, iconSize()))]; }
    int iconSize() { return p.getInt(ICON_SIZE, 1); }
    boolean labels() { return p.getBoolean(LABELS, true); }
    boolean darkGlass() { return p.getBoolean(DARK_GLASS, false); }
    boolean clock() { return p.getBoolean(CLOCK, true); }
    boolean batteryWidget() { return p.getBoolean(BATTERY_WIDGET, true); }
    boolean smooth() { return p.getBoolean(SMOOTH, false); }
    Glass.Palette palette() { return Glass.Palette.of(p.getInt(PALETTE, 0)); }
    boolean aurora() { return p.getBoolean(AURORA, true); }
    boolean auroraMoves() { return p.getBoolean(AURORA_MOVES, true) && !smooth(); }
    boolean statusBar() { return p.getBoolean(STATUS_BAR, true); }
    boolean chargeAnim() { return p.getBoolean(CHARGE_ANIM, true); }
    boolean batteryPercent() { return p.getBoolean(BATTERY_PERCENT, true); }
    boolean iconGlow() { return p.getBoolean(ICON_GLOW, true) && !smooth(); }

    StatusBarView.Look statusLook() { return pick(StatusBarView.Look.values(), STATUS_LOOK, 1); }
    BatteryView.Style batteryStyle() { return pick(BatteryView.Style.values(), BATTERY_STYLE, 0); }
    BatteryView.Tint batteryTint() { return pick(BatteryView.Tint.values(), BATTERY_TINT, 0); }

    private <T> T pick(T[] all, String key, int fallback) {
        int i = p.getInt(key, fallback);
        return all[Math.max(0, Math.min(all.length - 1, i))];
    }

    /** The stored switch itself, before smooth mode overrides it. */
    boolean raw(String key, boolean fallback) { return p.getBoolean(key, fallback); }
    void put(String key, boolean v) { p.edit().putBoolean(key, v).apply(); }
    void put(String key, int v) { p.edit().putInt(key, v).apply(); }

    boolean dockSet() { return p.getBoolean(DOCK_SET, false); }

    List<String> dock() {
        List<String> out = new ArrayList<>();
        String s = p.getString(DOCK, "");
        for (String line : s.split("\n")) if (!line.isEmpty()) out.add(line);
        return out;
    }

    void setDock(List<String> keys) {
        StringBuilder b = new StringBuilder();
        for (String k : keys) b.append(k).append('\n');
        p.edit().putString(DOCK, b.toString()).putBoolean(DOCK_SET, true).apply();
    }
}
