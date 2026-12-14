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
    static final String SMOOTH = "smooth_mode";       // fewer effects for slow tablets
    static final String DOCK = "dock";                // flattened components, '\n'-separated
    static final String DOCK_SET = "dock_set";        // whether the dock was ever filled

    static final int[] ICON_DP = {54, 66, 78};
    static final int MAX_DOCK = 8;

    private final SharedPreferences p;

    Prefs(Context c) {
        p = c.getSharedPreferences(NAME, Context.MODE_PRIVATE);
    }

    int iconDp() {
        int i = p.getInt(ICON_SIZE, 1);
        return ICON_DP[Math.max(0, Math.min(ICON_DP.length - 1, i))];
    }

    int iconSize() { return p.getInt(ICON_SIZE, 1); }
    boolean labels() { return p.getBoolean(LABELS, true); }
    boolean darkGlass() { return p.getBoolean(DARK_GLASS, false); }
    boolean clock() { return p.getBoolean(CLOCK, true); }
    boolean smooth() { return p.getBoolean(SMOOTH, false); }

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
