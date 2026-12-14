// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

/** Settings: white rounded cards on grey, under a header in the chosen theme's colours. */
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
        body.setPadding(dp(20), dp(16), dp(20), dp(32));
        scroll.addView(body);
        setContentView(scroll);
    }

    @Override
    protected void onResume() {
        super.onResume();
        render();  // permissions may have changed in Android's settings
    }

    private void render() {
        body.removeAllViews();
        Glass.Palette pal = prefs.palette();

        // Header: the theme's gradient.
        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable hg = new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[] {pal.bottom, pal.accent, pal.glow2});
        hg.setCornerRadius(dp(24));
        header.setBackground(hg);
        header.setPadding(dp(24), dp(22), dp(24), dp(22));
        TextView title = new TextView(this);
        title.setText(R.string.settings_title);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 30);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.WHITE);
        TextView sub = new TextView(this);
        sub.setText("Theme: " + pal.label);
        sub.setTextColor(0xE6FFFFFF);
        sub.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        header.addView(title);
        header.addView(sub);
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-1, -2);
        hl.bottomMargin = dp(8);
        body.addView(header, hl);

        LinearLayout start = card("Start");
        action(start, "Set as home screen", "Choose Glass Launcher as this tablet's home app",
                () -> startActivity(new Intent(Settings.ACTION_HOME_SETTINGS)));
        action(start, "Notifications in Control Center",
                NotifService.allowed(this) ? "Allowed" : "Not allowed: tap to allow Notification access",
                () -> startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
        action(start, "Brightness and rotation toggles",
                Settings.System.canWrite(this) ? "Allowed" : "Not allowed: tap to allow \"Modify system settings\"",
                () -> startActivity(new Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS,
                        Uri.parse("package:" + getPackageName()))));

        LinearLayout theme = card("Theme");
        swatches(theme, pal);
        choice(theme, "Colour theme", Glass.Palette.values(), pal.ordinal(), Prefs.PALETTE, x -> x.label);
        String[] backs = {"Blue aurora (built in)", "My wallpaper"};
        choiceStrings(theme, "Background", backs, prefs.aurora() ? 0 : 1,
                i -> prefs.put(Prefs.AURORA, i == 0));
        if (prefs.aurora())
            toggle(theme, "Moving aurora", "The glow drifts slowly behind the icons", prefs.raw(Prefs.AURORA_MOVES, true), Prefs.AURORA_MOVES);
        if (!prefs.aurora())
            action(theme, "Change wallpaper", null, () -> startActivity(
                    Intent.createChooser(new Intent(Intent.ACTION_SET_WALLPAPER), "Wallpaper")));
        toggle(theme, "Dark glass", "Deeper glass for bright wallpapers", prefs.darkGlass(), Prefs.DARK_GLASS);
        toggle(theme, "Icon glow", "A soft blue light under icons and cards", prefs.raw(Prefs.ICON_GLOW, true), Prefs.ICON_GLOW);

        LinearLayout bar = card("Status bar and battery");
        toggle(bar, "Custom status bar", "Glass Launcher's own bar on the home screen; pull it down for the Control Center",
                prefs.statusBar(), Prefs.STATUS_BAR);
        if (prefs.statusBar()) {
            choice(bar, "Status bar look", StatusBarView.Look.values(), prefs.statusLook().ordinal(), Prefs.STATUS_LOOK, x -> x.label);
            choice(bar, "Battery style", BatteryView.Style.values(), prefs.batteryStyle().ordinal(), Prefs.BATTERY_STYLE,
                    x -> x == BatteryView.Style.BAR ? "Bar (charging bar across the top)" : x.label);
            choice(bar, "Battery colour", BatteryView.Tint.values(), prefs.batteryTint().ordinal(), Prefs.BATTERY_TINT, x -> x.label);
            toggle(bar, "Battery percentage", null, prefs.batteryPercent(), Prefs.BATTERY_PERCENT);
        }
        toggle(bar, "Charging animation", "A glowing card when the charger is plugged in on the home screen",
                prefs.chargeAnim(), Prefs.CHARGE_ANIM);

        LinearLayout home = card("Home screen");
        String[] sizes = {"Small", "Medium", "Large"};
        choiceStrings(home, "Icon size", sizes, prefs.iconSize(), i -> prefs.put(Prefs.ICON_SIZE, i));
        toggle(home, "App names", "Show names under icons", prefs.labels(), Prefs.LABELS);
        toggle(home, "Clock widget", null, prefs.clock(), Prefs.CLOCK);
        toggle(home, "Battery widget", null, prefs.batteryWidget(), Prefs.BATTERY_WIDGET);

        LinearLayout speed = card("Performance");
        toggle(speed, "Smooth mode", "For slower tablets: no blur, glow, moving aurora or animations",
                prefs.smooth(), Prefs.SMOOTH);

        TextView tip = new TextView(this);
        tip.setText("Tips: pull down the status bar or the widgets for the Control Center. Pull down on "
                + "the icons to search. Long-press an icon for the dock or to uninstall it. Long-press "
                + "empty space to switch theme.");
        tip.setTextColor(0xFF6D6D72);
        tip.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        tip.setPadding(dp(8), dp(4), dp(8), 0);
        body.addView(tip);
    }

    /** The themes as round colour swatches; the chosen one ringed. */
    private void swatches(LinearLayout card, Glass.Palette current) {
        LinearLayout r = new LinearLayout(this);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(16), dp(14), dp(16), dp(8));
        for (Glass.Palette p : Glass.Palette.values()) {
            View v = new View(this);
            GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                    new int[] {p.glow1, p.accent, p.glow2});
            g.setShape(GradientDrawable.OVAL);
            if (p == current) g.setStroke(dp(3), 0xFF1C1C1E);
            v.setBackground(g);
            v.setContentDescription(p.label);
            v.setOnClickListener(x -> { prefs.put(Prefs.PALETTE, p.ordinal()); render(); });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(40), dp(40));
            lp.rightMargin = dp(14);
            r.addView(v, lp);
        }
        card.addView(r);
    }

    interface Label<T> { String of(T t); }
    interface IntSink { void set(int i); }

    private <T> void choice(LinearLayout card, String label, T[] all, int current, String key, Label<T> name) {
        String[] labels = new String[all.length];
        for (int i = 0; i < all.length; i++) labels[i] = name.of(all[i]);
        choiceStrings(card, label, labels, current, i -> prefs.put(key, i));
    }

    private void choiceStrings(LinearLayout card, String label, String[] labels, int current, IntSink sink) {
        action(card, label, labels[Math.max(0, Math.min(labels.length - 1, current))], () ->
                new AlertDialog.Builder(this, android.R.style.Theme_Material_Light_Dialog_Alert)
                        .setTitle(label)
                        .setSingleChoiceItems(labels, current, (d, which) -> {
                            sink.set(which);
                            d.dismiss();
                            render();
                        })
                        .show());
    }

    private LinearLayout card(String heading) {
        TextView h = new TextView(this);
        h.setText(heading.toUpperCase(java.util.Locale.ROOT));
        h.setTextColor(0xFF6D6D72);
        h.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f);
        h.setPadding(dp(16), dp(14), 0, dp(6));
        body.addView(h);
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.WHITE);
        bg.setCornerRadius(dp(16));
        c.setBackground(bg);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = dp(8);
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
        sw.setOnCheckedChangeListener((b, checked) -> {
            prefs.put(key, checked);
            // Some switches show or hide others.
            if (key.equals(Prefs.STATUS_BAR) || key.equals(Prefs.SMOOTH)) r.post(this::render);
        });
        r.addView(sw);
        r.setOnClickListener(v -> sw.toggle());
    }

    private int dp(float v) {
        return Glass.dp(this, v);
    }
}
