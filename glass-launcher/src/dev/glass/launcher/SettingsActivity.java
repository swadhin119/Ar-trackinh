// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

/** Settings, grouped in white rounded cards on grey. */
public final class SettingsActivity extends Activity {
    private Prefs prefs;
    private LinearLayout body;

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        prefs = new Prefs(this);
        ScrollView scroll = new ScrollView(this);
        scroll.setFitsSystemWindows(true);
        body = new LinearLayout(this);
        body.setOrientation(LinearLayout.VERTICAL);
        body.setPadding(dp(20), dp(20), dp(20), dp(32));
        scroll.addView(body);
        setContentView(scroll);
        render();
    }

    private void render() {
        body.removeAllViews();
        TextView title = new TextView(this);
        title.setText(R.string.settings_title);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 32);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.BLACK);
        title.setPadding(dp(4), dp(8), 0, dp(16));
        body.addView(title);

        LinearLayout start = card("Start");
        action(start, "Set as home screen", "Choose Glass Launcher as this tablet's home app",
                () -> startActivity(new Intent(android.provider.Settings.ACTION_HOME_SETTINGS)));
        action(start, "Change wallpaper", null, () -> startActivity(
                Intent.createChooser(new Intent(Intent.ACTION_SET_WALLPAPER), "Wallpaper")));

        LinearLayout look = card("Look");
        String[] sizes = {"Small", "Medium", "Large"};
        int s = prefs.iconSize();
        action(look, "Icon size", sizes[s], () -> {
            prefs.put(Prefs.ICON_SIZE, (s + 1) % sizes.length);
            render();
        });
        toggle(look, "App names", "Show names under icons", prefs.labels(), Prefs.LABELS);
        toggle(look, "Dark glass", "Darker dock, clock and search for bright wallpapers", prefs.darkGlass(), Prefs.DARK_GLASS);
        toggle(look, "Clock widget", "Date and time at the top of the home screen", prefs.clock(), Prefs.CLOCK);

        LinearLayout speed = card("Performance");
        toggle(speed, "Smooth mode", "For slower tablets: no blur, no icon and opening animations",
                prefs.smooth(), Prefs.SMOOTH);

        TextView tip = new TextView(this);
        tip.setText("Tips: swipe down on the home screen to search. Long-press an icon to put it "
                + "in the dock or uninstall it. Long-press empty space for these settings.");
        tip.setTextColor(0xFF6D6D72);
        tip.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        tip.setPadding(dp(8), dp(4), dp(8), 0);
        body.addView(tip);
    }

    private LinearLayout card(String heading) {
        TextView h = new TextView(this);
        h.setText(heading.toUpperCase(java.util.Locale.ROOT));
        h.setTextColor(0xFF6D6D72);
        h.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f);
        h.setPadding(dp(16), dp(10), 0, dp(6));
        body.addView(h);
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.WHITE);
        bg.setCornerRadius(dp(14));
        c.setBackground(bg);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = dp(18);
        body.addView(c, lp);
        return c;
    }

    private LinearLayout row(LinearLayout card, String label, String detail) {
        if (card.getChildCount() > 0) {
            View line = new View(this);
            line.setBackgroundColor(0xFFE5E5EA);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, Math.max(1, dp(0.6f)));
            lp.leftMargin = dp(16);
            card.addView(line, lp);
        }
        LinearLayout r = new LinearLayout(this);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(16), dp(12), dp(16), dp(12));
        r.setMinimumHeight(dp(52));
        LinearLayout texts = new LinearLayout(this);
        texts.setOrientation(LinearLayout.VERTICAL);
        TextView l = new TextView(this);
        l.setText(label);
        l.setTextColor(Color.BLACK);
        l.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        texts.addView(l);
        if (detail != null) {
            TextView d = new TextView(this);
            d.setText(detail);
            d.setTextColor(0xFF8E8E93);
            d.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
            texts.addView(d);
        }
        r.addView(texts, new LinearLayout.LayoutParams(0, -2, 1f));
        card.addView(r);
        return r;
    }

    private void action(LinearLayout card, String label, String detail, Runnable run) {
        LinearLayout r = row(card, label, detail);
        TextView chevron = new TextView(this);
        chevron.setText("›");
        chevron.setTextColor(0xFFC7C7CC);
        chevron.setTextSize(TypedValue.COMPLEX_UNIT_SP, 22);
        r.addView(chevron);
        r.setBackgroundResource(android.R.drawable.list_selector_background);
        r.setOnClickListener(v -> run.run());
    }

    private void toggle(LinearLayout card, String label, String detail, boolean on, String key) {
        LinearLayout r = row(card, label, detail);
        Switch sw = new Switch(this);
        sw.setChecked(on);
        sw.setOnCheckedChangeListener((b, checked) -> prefs.put(key, checked));
        r.addView(sw);
        r.setOnClickListener(v -> sw.toggle());
    }

    private int dp(float v) {
        return Glass.dp(this, v);
    }
}
