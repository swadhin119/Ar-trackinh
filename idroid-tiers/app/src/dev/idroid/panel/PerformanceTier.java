// SPDX-License-Identifier: GPL-3.0-or-later

package dev.idroid.panel;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * How much of iOS / iPadOS this phone gets, chosen from its memory as sold.
 *
 * <ul>
 *   <li>{@link #FULL} (8 GB or more): everything, at the screen's full refresh rate.</li>
 *   <li>{@link #BALANCED} (6 GB): refresh capped at 90 Hz, slower motion sensors, and iOS
 *       sheds background extensions a little earlier.</li>
 *   <li>{@link #LITE} (4 GB or less): for smoothness, refresh capped at 60 Hz, the phone's
 *       display drawn at 2x, the iOS camera off, motion sensors at 50 Hz, and iOS sheds
 *       widgets and non-core daemons well before Android runs out of memory.</li>
 * </ul>
 *
 * Settings can override the automatic choice. Read at boot: a change applies from the next one.
 */
enum PerformanceTier {
    FULL(R.string.tier_full, R.string.tier_full_detail, 0, 3, true, 5_000, 12, 6),
    BALANCED(R.string.tier_balanced, R.string.tier_balanced_detail, 90, 3, true, 10_000, 15, 8),
    LITE(R.string.tier_lite, R.string.tier_lite_detail, 60, 2, false, 20_000, 20, 10);

    static final String PREFS = "panel", PREF = "performance_tier", AUTO = "AUTO";

    final int label, detail;
    /** Highest refresh rate iOS is given, in Hz; 0: as fast as the screen allows. */
    final int maxRefresh;
    /** Highest phone display scale (3 = full sharpness, 2 = fewer pixels to draw). */
    final int maxScale;
    /** Whether the Android camera is offered to iOS. */
    final boolean camera;
    /** Shortest interval between motion sensor samples, in microseconds. */
    final int sensorMinUs;
    /** Free-memory percentages below which ikernel sheds extensions, then non-core daemons. */
    final int shedPct, shedSeverePct;

    PerformanceTier(int label, int detail, int maxRefresh, int maxScale, boolean camera,
                    int sensorMinUs, int shedPct, int shedSeverePct) {
        this.label = label;
        this.detail = detail;
        this.maxRefresh = maxRefresh;
        this.maxScale = maxScale;
        this.camera = camera;
        this.sensorMinUs = sensorMinUs;
        this.shedPct = shedPct;
        this.shedSeverePct = shedSeverePct;
    }

    /** Memory as sold in GB: what Android reports, rounded up to the nearest size sold. */
    static int soldMemoryGb(Context c) {
        long total = Setup.totalMemory(c);
        for (int gb : new int[] {2, 3, 4, 6, 8, 10, 12, 16, 18, 20, 24})
            if (total <= ((long) gb << 30)) return gb;
        return 32;
    }

    /** The tier this phone's memory calls for. */
    static PerformanceTier forMemory(int gb) {
        if (gb >= 8) return FULL;
        if (gb >= 6) return BALANCED;
        return LITE;
    }

    static PerformanceTier auto(Context c) {
        return forMemory(soldMemoryGb(c));
    }

    /** The chosen tier: Settings' override, or the automatic one. */
    static PerformanceTier current(Context c) {
        String saved = prefs(c).getString(PREF, AUTO);
        if (!AUTO.equals(saved)) {
            try { return valueOf(saved); }
            catch (IllegalArgumentException ignored) { }
        }
        return auto(c);
    }

    /** Whether the tier was chosen by hand rather than from memory. */
    static boolean overridden(Context c) {
        return !AUTO.equals(prefs(c).getString(PREF, AUTO));
    }

    /** Saves a choice; null: back to automatic. */
    static void save(Context c, PerformanceTier tier) {
        prefs(c).edit().putString(PREF, tier == null ? AUTO : tier.name()).apply();
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    /** `rate` lowered to this tier's cap (0 or less: no rate known, the cap itself). */
    float capRefresh(float rate) {
        if (maxRefresh <= 0) return rate;
        return rate <= 0 ? maxRefresh : Math.min(rate, maxRefresh);
    }

    /** The phone display quality to boot with, given the one Settings chose. */
    int capScale(int quality) {
        if (maxScale >= 3) return quality;
        // Automatic or full sharpness become 2x; 2x stays.
        return 2;
    }

    /** ikernel's --shed option for this tier. */
    String shedSpec() {
        return shedPct + ":" + shedSeverePct;
    }
}
