// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;

/** The frosted panels: translucent, rounded, with a thin bright edge. */
final class Glass {
    private Glass() {}

    static int dp(Context c, float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                c.getResources().getDisplayMetrics()));
    }

    static GradientDrawable panel(Context c, float radiusDp, boolean dark) {
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.RECTANGLE);
        d.setCornerRadius(dp(c, radiusDp));
        if (dark) {
            d.setColor(0x8C1C1C1E);
            d.setStroke(Math.max(1, dp(c, 0.7f)), 0x33FFFFFF);
        } else {
            d.setColor(0x47FFFFFF);
            d.setStroke(Math.max(1, dp(c, 0.7f)), 0x66FFFFFF);
        }
        return d;
    }

    static GradientDrawable dot(Context c, boolean active) {
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.OVAL);
        d.setColor(active ? 0xF2FFFFFF : 0x66FFFFFF);
        int s = dp(c, 7);
        d.setSize(s, s);
        return d;
    }
}
