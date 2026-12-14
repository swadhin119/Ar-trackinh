// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.util.TypedValue;

/** The colour themes and the frosted, tinted panels drawn in them. */
final class Glass {
    private Glass() {}

    /** A theme: the aurora's colours and the tint of every glass panel. */
    enum Palette {
        OCEAN("Ocean Blue", 0xFF0A1633, 0xFF12306E, 0xFF3B82F6, 0xFF22D3EE, 0xFF6366F1),
        ICE("Ice Glass", 0xFF0E2238, 0xFF1D4E7A, 0xFF7DD3FC, 0xFFBAE6FD, 0xFF38BDF8),
        NEON("Neon Blue", 0xFF050B1F, 0xFF0B1E4D, 0xFF2563EB, 0xFF06B6D4, 0xFFA855F7),
        MIDNIGHT("Midnight Violet", 0xFF0B0820, 0xFF221650, 0xFF6366F1, 0xFF3B82F6, 0xFFC084FC),
        MINT("Blue Mint", 0xFF06202A, 0xFF0F3D4D, 0xFF14B8A6, 0xFF38BDF8, 0xFF3B82F6);

        final String label;
        /** Background top and bottom, then the accent and two glow colours. */
        final int top, bottom, accent, glow1, glow2;

        Palette(String label, int top, int bottom, int accent, int glow1, int glow2) {
            this.label = label;
            this.top = top;
            this.bottom = bottom;
            this.accent = accent;
            this.glow1 = glow1;
            this.glow2 = glow2;
        }

        static Palette of(int i) {
            Palette[] all = values();
            return all[Math.max(0, Math.min(all.length - 1, i))];
        }
    }

    static int dp(Context c, float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                c.getResources().getDisplayMetrics()));
    }

    /** Keeps the system's status bar hidden on a dialog's window too, where the home screen hides it. */
    static void hideStatusBar(android.view.Window w, boolean hide) {
        if (!hide) return;
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            android.view.WindowInsetsController c = w.getInsetsController();
            if (c != null) {
                c.setSystemBarsBehavior(android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                c.hide(android.view.WindowInsets.Type.statusBars());
            }
        } else {
            android.view.View d = w.getDecorView();
            d.setSystemUiVisibility(d.getSystemUiVisibility() | android.view.View.SYSTEM_UI_FLAG_FULLSCREEN
                    | android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        }
    }

    static int alpha(int color, int a) {
        return (color & 0x00FFFFFF) | (a << 24);
    }

    /**
     * A glass panel: a diagonal wash of the accent over white, a bright rim, and a sheen on its
     * upper half. `dark` deepens it for bright wallpapers.
     */
    static Drawable panel(Context c, float radiusDp, Palette p, boolean dark) {
        float r = dp(c, radiusDp);
        GradientDrawable body = new GradientDrawable(GradientDrawable.Orientation.TL_BR, dark
                ? new int[] {alpha(p.bottom, 0xCC), alpha(p.top, 0xD9)}
                : new int[] {alpha(p.glow1, 0x40), alpha(0xFFFFFF, 0x2E), alpha(p.accent, 0x47)});
        body.setCornerRadius(r);
        body.setStroke(Math.max(1, dp(c, 1.2f)), dark ? alpha(p.glow1, 0x66) : alpha(p.glow1, 0x8C));
        GradientDrawable sheen = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                new int[] {0x38FFFFFF, 0x0AFFFFFF, 0x00FFFFFF});
        sheen.setCornerRadius(r);
        return new LayerDrawable(new Drawable[] {body, sheen});
    }

    /** A round glass button, lit with the accent when `on`. */
    static Drawable circle(Context c, Palette p, boolean on) {
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.OVAL);
        if (on) {
            d.setColors(new int[] {p.glow1, p.accent});
            d.setOrientation(GradientDrawable.Orientation.TL_BR);
            d.setStroke(Math.max(1, dp(c, 1f)), 0x99FFFFFF);
        } else {
            d.setColor(0x33FFFFFF);
            d.setStroke(Math.max(1, dp(c, 1f)), 0x4DFFFFFF);
        }
        return d;
    }

    static GradientDrawable dot(Context c, Palette p, boolean active) {
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.RECTANGLE);
        d.setCornerRadius(dp(c, 4));
        d.setColor(active ? p.glow1 : 0x66FFFFFF);
        return d;
    }
}
