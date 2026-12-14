// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.app.Activity;
import android.app.ActivityOptions;
import android.app.AlertDialog;
import android.app.Dialog;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.ViewOutlineProvider;
import android.graphics.Outline;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.PopupMenu;
import android.widget.ScrollView;
import android.widget.TextClock;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.Executors;

/** The home screen: a clock card, pages of app icons, page dots, and a frosted dock. */
public final class LauncherActivity extends Activity implements PagedView.Listener {
    private final Handler main = new Handler(Looper.getMainLooper());
    private Prefs prefs;
    private Apps apps;
    private List<Apps.App> all = new ArrayList<>();
    private final Map<String, Apps.App> byKey = new HashMap<>();

    private FrameLayout root;
    private LinearLayout content, dots, dock;
    private PagedView pages;
    private View clock;
    private Dialog search;
    private AuroraView aurora;
    private StatusBarView statusBar;
    private BatteryView topBar;
    private ControlCenter controlCenter;
    private FrameLayout chargeOverlay;
    private boolean resumed;
    private int topInset;
    private Glass.Palette pal;

    /** -1 until the first battery report; then whether a charger was connected. */
    private int wasPlugged = -1;

    /**
     * Plugged in while the home screen shows: the charging card. Watched through the battery's
     * own reports, which every device sends, rather than the power-connected broadcast alone.
     */
    private final BroadcastReceiver powerConnected = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            int plugged = i.getIntExtra(android.os.BatteryManager.EXTRA_PLUGGED, 0) != 0 ? 1 : 0;
            boolean nowPlugged = wasPlugged == 0 && plugged == 1;
            wasPlugged = plugged;
            if (nowPlugged && resumed && prefs.chargeAnim()) main.postDelayed(LauncherActivity.this::showCharging, 300);
        }
    };
    private boolean dirty;
    private int builtWidth, builtHeight;

    private final SharedPreferences.OnSharedPreferenceChangeListener prefsChanged = (sp, key) -> dirty = true;

    private final BroadcastReceiver packagesChanged = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { reload(); }
    };

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        prefs = new Prefs(this);
        apps = new Apps(this);
        edgeToEdge();

        root = new FrameLayout(this);
        aurora = new AuroraView(this);
        root.addView(aurora, new FrameLayout.LayoutParams(-1, -1));
        content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setClipChildren(false);
        root.addView(content, new FrameLayout.LayoutParams(-1, -1));
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            // With the system's status bar hidden only a camera cutout keeps its room.
            int top = ins.getSystemWindowInsetTop();
            if (ins.getDisplayCutout() != null) top = Math.max(top, ins.getDisplayCutout().getSafeInsetTop());
            topInset = top;
            content.setPadding(ins.getSystemWindowInsetLeft(), top,
                    ins.getSystemWindowInsetRight(), ins.getSystemWindowInsetBottom());
            return ins.consumeSystemWindowInsets();
        });

        pages = new PagedView(this);
        pages.setListener(this);
        pages.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            if (r - l != builtWidth || b - t != builtHeight) main.post(this::render);
        });
        dots = new LinearLayout(this);
        dots.setGravity(Gravity.CENTER);
        dock = new LinearLayout(this);
        dock.setGravity(Gravity.CENTER);
        dock.setOrientation(LinearLayout.HORIZONTAL);
        setContentView(root);

        getSharedPreferences(Prefs.NAME, MODE_PRIVATE).registerOnSharedPreferenceChangeListener(prefsChanged);
        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_PACKAGE_ADDED);
        f.addAction(Intent.ACTION_PACKAGE_REMOVED);
        f.addAction(Intent.ACTION_PACKAGE_CHANGED);
        f.addDataScheme("package");
        // Android 14+ wants the receiver's export state said; these broadcasts come from the system.
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(packagesChanged, f, Context.RECEIVER_EXPORTED);
        else registerReceiver(packagesChanged, f);
        IntentFilter power = new IntentFilter(Intent.ACTION_BATTERY_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(powerConnected, power, Context.RECEIVER_EXPORTED);
        else registerReceiver(powerConnected, power);
        assemble();
        reload();
    }

    @Override
    protected void onDestroy() {
        unregisterReceiver(packagesChanged);
        unregisterReceiver(powerConnected);
        getSharedPreferences(Prefs.NAME, MODE_PRIVATE).unregisterOnSharedPreferenceChangeListener(prefsChanged);
        super.onDestroy();
    }

    @Override
    protected void onResume() {
        super.onResume();
        resumed = true;
        systemBars();
        aurora.setRunning(true);
        if (dirty) {
            dirty = false;
            assemble();
            render();
        }
    }

    @Override
    protected void onPause() {
        resumed = false;
        aurora.setRunning(false);
        super.onPause();
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (focus) systemBars();
    }

    /** The system's status bar hidden on home where ours stands in (a swipe from the edge shows it). */
    private void systemBars() {
        boolean hide = prefs.statusBar();
        Window w = getWindow();
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = w.getInsetsController();
            if (c == null) return;
            c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            if (hide) c.hide(WindowInsets.Type.statusBars()); else c.show(WindowInsets.Type.statusBars());
        } else {
            int flags = View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN;
            if (hide) flags |= View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
            w.getDecorView().setSystemUiVisibility(flags);
        }
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        // Home pressed on the home screen: back to the first page.
        if (controlCenter != null && controlCenter.showing()) controlCenter.dismiss();
        else if (chargeOverlay != null) hideCharging();
        else if (search != null && search.isShowing()) search.dismiss();
        else if (pages.page() != 0) pages.snapTo(0);
    }

    @Override
    public void onBackPressed() {
        if (pages.page() != 0) pages.snapTo(0);
    }

    @Override
    public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        builtWidth = builtHeight = 0;  // the next layout builds the pages for the new shape
    }

    private void edgeToEdge() {
        Window w = getWindow();
        if (Build.VERSION.SDK_INT >= 30) {
            w.setDecorFitsSystemWindows(false);
        } else {
            w.getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN);
        }
    }

    /** The fixed parts, in order: clock, pages, dots, dock. */
    private void assemble() {
        content.removeAllViews();
        pal = prefs.palette();
        aurora.setVisibility(prefs.aurora() ? View.VISIBLE : View.GONE);
        aurora.setPalette(pal, prefs.auroraMoves());
        systemBars();

        topBar = null;
        statusBar = null;
        if (prefs.statusBar()) {
            if (prefs.batteryStyle() == BatteryView.Style.BAR) {
                // The charging bar: a thin full-width strip at the very top.
                topBar = new BatteryView(this);
                topBar.configure(BatteryView.Style.BAR, prefs.batteryTint(), pal, false, false);
                LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(-1, -2);
                tl.setMargins(dp(10), dp(4), dp(10), 0);
                content.addView(topBar, tl);
            }
            statusBar = new StatusBarView(this);
            statusBar.configure(prefs.statusLook(), pal, prefs.batteryStyle(), prefs.batteryTint(), prefs.batteryPercent());
            LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(-1, -2);
            boolean pill = prefs.statusLook() == StatusBarView.Look.GLASS;
            sl.setMargins(pill ? dp(14) : 0, pill ? dp(6) : 0, pill ? dp(14) : 0, 0);
            content.addView(statusBar, sl);
            pullDown(statusBar, this::openControlCenter);
            statusBar.setOnClickListener(v -> openControlCenter());
        }

        LinearLayout widgets = new LinearLayout(this);
        widgets.setOrientation(LinearLayout.HORIZONTAL);
        widgets.setClipChildren(false);
        clock = prefs.clock() ? clockCard() : null;
        if (clock != null) widgets.addView(clock, new LinearLayout.LayoutParams(-2, dp(124)));
        if (prefs.batteryWidget()) {
            LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-2, dp(124));
            if (clock != null) bl.leftMargin = dp(16);
            widgets.addView(batteryCard(), bl);
        }
        if (widgets.getChildCount() > 0) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
            lp.setMargins(dp(28), dp(14), dp(28), 0);
            content.addView(widgets, lp);
            pullDown(widgets, this::openControlCenter);
        }
        content.addView(pages, new LinearLayout.LayoutParams(-1, 0, 1f));
        content.addView(dots, new LinearLayout.LayoutParams(-1, dp(22)));
        LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-2, -2);
        dl.gravity = Gravity.CENTER_HORIZONTAL;
        dl.setMargins(dp(16), dp(6), dp(16), dp(14));
        content.addView(dock, dl);
        builtWidth = builtHeight = 0;
    }

    private View clockCard() {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(Glass.panel(this, 28, pal, prefs.darkGlass()));
        card.setPadding(dp(22), dp(14), dp(28), dp(14));
        card.setGravity(Gravity.CENTER_VERTICAL);
        glow(card);
        TextClock date = new TextClock(this);
        date.setFormat12Hour("EEEE, d MMMM");
        date.setFormat24Hour("EEEE, d MMMM");
        styleText(date, 15, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        TextClock time = new TextClock(this);
        time.setFormat12Hour("h:mm");
        time.setFormat24Hour("H:mm");
        styleText(time, 54, Typeface.create("sans-serif-light", Typeface.NORMAL));
        time.setIncludeFontPadding(false);
        card.addView(date);
        card.addView(time);
        return card;
    }

    /** The battery widget: a big ring with the level, a bolt while charging. */
    private View batteryCard() {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.HORIZONTAL);
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setBackground(Glass.panel(this, 28, pal, prefs.darkGlass()));
        card.setPadding(dp(20), dp(14), dp(24), dp(14));
        glow(card);
        BatteryView ring = new BatteryView(this);
        ring.configure(BatteryView.Style.RING, prefs.batteryTint(), pal, false, true);
        card.addView(ring);
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setPadding(dp(14), 0, 0, 0);
        TextView title = new TextView(this);
        title.setText("Battery");
        styleText(title, 16, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        TextView sub = new TextView(this);
        sub.setText("This tablet");
        styleText(sub, 13, Typeface.DEFAULT);
        sub.setAlpha(0.8f);
        t.addView(title);
        t.addView(sub);
        card.addView(t);
        card.setOnClickListener(v -> startActivity(new Intent(Intent.ACTION_POWER_USAGE_SUMMARY)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)));
        return card;
    }

    /** A soft coloured shadow under a glass card (none in smooth mode). */
    private void glow(View v) {
        // Translucent glass shows any shadow under it as a dark smudge: the glow is the panel's
        // lit rim instead (Glass.panel), and opaque icons keep a real coloured shadow.
    }

    /** A downward drag on `v` runs `r`. */
    private void pullDown(View v, Runnable r) {
        final float[] y0 = new float[1];
        final boolean[] fired = new boolean[1];
        v.setOnTouchListener((view, e) -> {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: y0[0] = e.getRawY(); fired[0] = false; break;
                case MotionEvent.ACTION_MOVE:
                    if (!fired[0] && e.getRawY() - y0[0] > dp(24)) { fired[0] = true; r.run(); return true; }
                    break;
            }
            return fired[0];
        });
    }

    void openControlCenter() {
        if (controlCenter != null && controlCenter.showing()) return;
        if (search != null && search.isShowing()) search.dismiss();
        controlCenter = new ControlCenter(this, prefs);
        controlCenter.show(topInset);
    }

    /** The charging card: a large glowing ring in the middle of the screen for a few seconds. */
    private void showCharging() {
        hideCharging();
        chargeOverlay = new FrameLayout(this);
        chargeOverlay.setBackgroundColor(Glass.alpha(pal.top, 0x99));
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setGravity(Gravity.CENTER);
        card.setBackground(Glass.panel(this, 36, pal, prefs.darkGlass()));
        card.setPadding(dp(40), dp(30), dp(40), dp(28));
        glow(card);
        BatteryView ring = new BatteryView(this);
        ring.configure(BatteryView.Style.RING, prefs.batteryTint() == BatteryView.Tint.AUTO
                ? BatteryView.Tint.RAINBOW : prefs.batteryTint(), pal, false, true);
        ring.setBigScale(5f);
        LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-2, -2);
        rl.bottomMargin = dp(18);
        card.addView(ring, rl);
        TextView title = new TextView(this);
        title.setGravity(Gravity.CENTER);
        Intent b = BatteryView.sticky(this);
        int lv = b == null ? 0 : Math.round(b.getIntExtra("level", 0) * 100f / Math.max(1, b.getIntExtra("scale", 100)));
        title.setText(lv + "%");
        title.setSingleLine(true);
        styleText(title, 34, Typeface.create("sans-serif-light", Typeface.NORMAL));
        card.addView(title, new LinearLayout.LayoutParams(-2, -2));
        TextView sub = new TextView(this);
        sub.setGravity(Gravity.CENTER);
        sub.setSingleLine(true);
        sub.setText(lv >= 100 ? "Fully charged" : "Charging");
        styleText(sub, 17, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        sub.setAlpha(0.85f);
        card.addView(sub, new LinearLayout.LayoutParams(-2, -2));
        chargeOverlay.addView(card, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        chargeOverlay.setOnClickListener(v -> hideCharging());
        root.addView(chargeOverlay, new FrameLayout.LayoutParams(-1, -1));
        if (!prefs.smooth()) {
            chargeOverlay.setAlpha(0f);
            card.setScaleX(0.8f);
            card.setScaleY(0.8f);
            chargeOverlay.animate().alpha(1f).setDuration(220).start();
            card.animate().scaleX(1f).scaleY(1f).setDuration(380)
                    .setInterpolator(new android.view.animation.OvershootInterpolator(1.4f)).start();
        }
        final View shown = chargeOverlay;
        main.postDelayed(() -> { if (chargeOverlay == shown) hideCharging(); }, 5000);
    }

    private void hideCharging() {
        if (chargeOverlay == null) return;
        View v = chargeOverlay;
        chargeOverlay = null;
        if (prefs.smooth()) root.removeView(v);
        else v.animate().alpha(0f).setDuration(250).withEndAction(() -> root.removeView(v)).start();
    }

    private void styleText(TextView t, float sp, Typeface face) {
        t.setTextColor(Color.WHITE);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(face);
        t.setShadowLayer(dp(3), 0, dp(1), 0x55000000);
    }

    /** Reads the installed apps in the background, then draws the home screen. */
    private void reload() {
        Executors.newSingleThreadExecutor().execute(() -> {
            List<Apps.App> loaded = apps.load();
            main.post(() -> {
                all = loaded;
                byKey.clear();
                for (Apps.App a : all) byKey.put(a.key(), a);
                if (!prefs.dockSet()) prefs.setDock(apps.defaultDock(all));
                builtWidth = builtHeight = 0;
                render();
            });
        });
    }

    private int iconPx() { return dp(prefs.iconDp()); }

    /** Builds the pages and the dock for the pages' current size. */
    private void render() {
        int w = pages.getWidth(), h = pages.getHeight();
        if (w == 0 || h == 0 || all.isEmpty()) return;
        builtWidth = w;
        builtHeight = h;
        apps.setIconSize(iconPx());

        // The dock: as many as fit, up to eight.
        List<String> dockKeys = new ArrayList<>();
        for (String k : prefs.dock()) if (byKey.containsKey(k)) dockKeys.add(k);
        int dockCell = iconPx() + dp(18);
        int fit = Math.max(3, (root.getWidth() - dp(80)) / dockCell);
        while (dockKeys.size() > Math.min(fit, Prefs.MAX_DOCK)) dockKeys.remove(dockKeys.size() - 1);
        dock.removeAllViews();
        dock.setBackground(Glass.panel(this, 32, pal, prefs.darkGlass()));
        glow(dock);
        dock.setPadding(dp(10), dp(10), dp(10), dp(10));
        for (String k : dockKeys) dock.addView(appView(byKey.get(k), false, true),
                new LinearLayout.LayoutParams(dockCell, iconPx() + dp(4)));
        dock.setVisibility(dockKeys.isEmpty() ? View.GONE : View.VISIBLE);

        // The pages: everything not in the dock, in a grid sized to the screen.
        List<Apps.App> grid = new ArrayList<>();
        for (Apps.App a : all) if (!dockKeys.contains(a.key())) grid.add(a);
        int cellW = iconPx() + dp(62), cellH = iconPx() + dp(prefs.labels() ? 44 : 26);
        int side = w >= dp(700) ? dp(40) : dp(12);
        int columns = clamp((w - 2 * side) / cellW, 4, 8);
        int rows = clamp((h - dp(16)) / cellH, 3, 7);
        int perPage = columns * rows;
        int previous = pages.page();
        pages.removeAllViews();
        for (int start = 0; start < grid.size(); start += perPage) {
            PagedView.Grid g = new PagedView.Grid(this, columns, rows);
            g.setPadding(side, dp(8), side, dp(8));
            for (int i = start; i < Math.min(grid.size(), start + perPage); i++)
                g.addView(appView(grid.get(i), prefs.labels(), false));
            pages.addView(g);
        }
        if (pages.getChildCount() == 0) pages.addView(new PagedView.Grid(this, columns, rows));
        pages.requestLayout();
        main.post(() -> pages.setPageNow(previous));
    }

    private static int clamp(int v, int lo, int hi) { return Math.max(lo, Math.min(hi, v)); }

    /** One app: its icon, and its name under it where labels are on. */
    private View appView(Apps.App app, boolean label, boolean docked) {
        LinearLayout cell = new LinearLayout(this);
        cell.setOrientation(LinearLayout.VERTICAL);
        cell.setGravity(Gravity.CENTER);
        cell.setClipChildren(false);
        cell.setDefaultFocusHighlightEnabled(false);
        ImageView icon = new ImageView(this);
        icon.setScaleType(ImageView.ScaleType.FIT_CENTER);
        cell.addView(icon, new LinearLayout.LayoutParams(iconPx(), iconPx()));
        apps.bind(app, icon);
        if (prefs.iconGlow()) {
            final float radius = iconPx() * 0.225f;
            icon.setOutlineProvider(new ViewOutlineProvider() {
                @Override public void getOutline(View v, Outline o) {
                    o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), radius);
                }
            });
            icon.setElevation(dp(6));
            if (Build.VERSION.SDK_INT >= 28) {
                icon.setOutlineSpotShadowColor(pal.glow1);
                icon.setOutlineAmbientShadowColor(pal.accent);
            }
        }
        if (label) {
            TextView name = new TextView(this);
            name.setText(app.label);
            styleText(name, 12.5f, Typeface.DEFAULT);
            name.setSingleLine(true);
            name.setEllipsize(TextUtils.TruncateAt.END);
            name.setGravity(Gravity.CENTER);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
            lp.topMargin = dp(6);
            lp.leftMargin = lp.rightMargin = dp(4);
            cell.addView(name, lp);
        }
        cell.setContentDescription(app.label);
        cell.setOnClickListener(v -> launch(app, icon));
        cell.setOnLongClickListener(v -> { appMenu(app, icon, docked); return true; });
        if (!prefs.smooth()) {
            cell.setOnTouchListener((v, e) -> {
                if (e.getActionMasked() == MotionEvent.ACTION_DOWN)
                    icon.animate().scaleX(0.88f).scaleY(0.88f).setDuration(110).start();
                else if (e.getActionMasked() == MotionEvent.ACTION_UP || e.getActionMasked() == MotionEvent.ACTION_CANCEL)
                    icon.animate().scaleX(1f).scaleY(1f).setDuration(160).start();
                return false;
            });
        }
        return cell;
    }

    private void launch(Apps.App app, View from) {
        Intent i = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                .setComponent(app.component)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
        int[] at = new int[2];
        from.getLocationOnScreen(at);
        i.setSourceBounds(new Rect(at[0], at[1], at[0] + from.getWidth(), at[1] + from.getHeight()));
        Bundle opts = prefs.smooth() ? null
                : ActivityOptions.makeClipRevealAnimation(from, 0, 0, from.getWidth(), from.getHeight()).toBundle();
        try {
            startActivity(i, opts);
        } catch (RuntimeException e) {
            Toast.makeText(this, R.string.cannot_open, Toast.LENGTH_SHORT).show();
        }
    }

    private void appMenu(Apps.App app, View anchor, boolean docked) {
        anchor.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
        PopupMenu menu = new PopupMenu(this, anchor);
        menu.getMenu().add(0, 1, 0, docked ? R.string.remove_dock : R.string.add_dock);
        menu.getMenu().add(0, 2, 1, R.string.app_info);
        menu.getMenu().add(0, 3, 2, R.string.uninstall);
        menu.setOnMenuItemClickListener(item -> {
            switch (item.getItemId()) {
                case 1: {
                    List<String> d = new ArrayList<>(prefs.dock());
                    if (docked) d.remove(app.key());
                    else if (d.size() >= Prefs.MAX_DOCK) {
                        Toast.makeText(this, R.string.dock_full, Toast.LENGTH_SHORT).show();
                        return true;
                    } else d.add(app.key());
                    prefs.setDock(d);
                    dirty = false;
                    render();
                    return true;
                }
                case 2:
                    startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", app.component.getPackageName(), null))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                    return true;
                case 3:
                    startActivity(new Intent(Intent.ACTION_DELETE,
                            Uri.fromParts("package", app.component.getPackageName(), null))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                    return true;
            }
            return false;
        });
        menu.show();
    }

    @Override
    public void onPage(int page, int count) {
        dots.removeAllViews();
        if (count < 2) return;
        for (int i = 0; i < count; i++) {
            View d = new View(this);
            d.setBackground(Glass.dot(this, pal, i == page));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(i == page ? 20 : 7), dp(7));
            lp.leftMargin = lp.rightMargin = dp(5);
            dots.addView(d, lp);
        }
    }

    @Override
    public void onLongPressEmpty() {
        String[] items = {"Control Center", "Next theme", getString(R.string.home_settings), getString(R.string.wallpaper)};
        new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setItems(items, (d, which) -> {
                    if (which == 0) openControlCenter();
                    else if (which == 1) {
                        prefs.put(Prefs.PALETTE, (pal.ordinal() + 1) % Glass.Palette.values().length);
                        dirty = false;
                        assemble();
                        render();
                        Toast.makeText(this, prefs.palette().label, Toast.LENGTH_SHORT).show();
                    }
                    else if (which == 2) startActivity(new Intent(this, SettingsActivity.class));
                    else startActivity(Intent.createChooser(new Intent(Intent.ACTION_SET_WALLPAPER),
                            getString(R.string.wallpaper)));
                })
                .show();
    }

    /** Pulled down: a frosted sheet with a search field and the apps that match. */
    @Override
    public void onSwipeDown() {
        if (search != null && search.isShowing()) return;
        search = new Dialog(this, android.R.style.Theme_Translucent_NoTitleBar);
        Window w = search.getWindow();
        w.setLayout(-1, -1);
        // Edge to edge like the home screen, the sheet's own scrim behind the bars.
        w.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS
                | WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION);
        w.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        w.setStatusBarColor(Color.TRANSPARENT);
        w.setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= 30) w.setDecorFitsSystemWindows(false);
        else w.getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN);
        boolean blur = Build.VERSION.SDK_INT >= 31 && !prefs.smooth()
                && getSystemService(WindowManager.class).isCrossWindowBlurEnabled();
        if (blur) {
            w.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND);
            w.getAttributes().setBlurBehindRadius(dp(36));
        }
        w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE
                | WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE);
        if (!prefs.smooth()) w.setWindowAnimations(android.R.style.Animation_Dialog);

        LinearLayout sheet = new LinearLayout(this);
        sheet.setOrientation(LinearLayout.VERTICAL);
        // Frosted where the system blurs behind windows; a deeper tint where it does not.
        sheet.setBackground(new android.graphics.drawable.GradientDrawable(
                android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM,
                new int[] {Glass.alpha(pal.top, blur ? 0x99 : 0xE6), Glass.alpha(pal.bottom, blur ? 0x8C : 0xE0)}));
        sheet.setPadding(0, content.getPaddingTop() + dp(24), 0, 0);
        int side = root.getWidth() >= dp(700) ? root.getWidth() / 5 : dp(20);

        EditText field = new EditText(this);
        field.setHint(R.string.search_hint);
        field.setHintTextColor(0xB3FFFFFF);
        field.setTextColor(Color.WHITE);
        field.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        field.setSingleLine(true);
        field.setImeOptions(EditorInfo.IME_ACTION_GO);
        field.setBackground(Glass.panel(this, 22, pal, prefs.darkGlass()));
        field.setPadding(dp(18), dp(12), dp(18), dp(12));
        LinearLayout.LayoutParams fl = new LinearLayout.LayoutParams(-1, -2);
        fl.leftMargin = fl.rightMargin = side;
        sheet.addView(field, fl);

        TextView empty = new TextView(this);
        styleText(empty, 15, Typeface.DEFAULT);
        empty.setText(R.string.no_results);
        empty.setGravity(Gravity.CENTER);
        empty.setPadding(0, dp(40), 0, 0);
        empty.setVisibility(View.GONE);
        sheet.addView(empty, new LinearLayout.LayoutParams(-1, -2));

        ScrollView scroll = new ScrollView(this);
        scroll.setClipToPadding(false);
        int columns = clamp((root.getWidth() - 2 * side) / (iconPx() + dp(62)), 4, 8);
        PagedView.Grid results = new PagedView.Grid(this, columns, 1);
        results.cellHeight = iconPx() + dp(44);
        results.setPadding(side, dp(20), side, dp(20));
        scroll.addView(results, new FrameLayout.LayoutParams(-1, -2));
        sheet.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1f));

        List<Apps.App> shown = new ArrayList<>();
        Runnable filter = () -> {
            String q = field.getText().toString().trim().toLowerCase(Locale.ROOT);
            results.removeAllViews();
            shown.clear();
            for (Apps.App a : all)
                if (q.isEmpty() || a.label.toLowerCase(Locale.ROOT).contains(q)) shown.add(a);
            for (Apps.App a : shown) {
                View v = appView(a, true, false);
                v.setOnClickListener(x -> { search.dismiss(); launch(a, x); });
                results.addView(v);
            }
            empty.setVisibility(shown.isEmpty() ? View.VISIBLE : View.GONE);
        };
        field.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void afterTextChanged(Editable s) { filter.run(); }
        });
        field.setOnEditorActionListener((v, action, ev) -> {
            if (!shown.isEmpty() && (action == EditorInfo.IME_ACTION_GO
                    || (ev != null && ev.getKeyCode() == KeyEvent.KEYCODE_ENTER))) {
                search.dismiss();
                launch(shown.get(0), v);
                return true;
            }
            return false;
        });
        // A tap on the empty sheet closes it.
        sheet.setOnClickListener(v -> search.dismiss());
        results.setOnClickListener(v -> search.dismiss());
        filter.run();
        search.setContentView(sheet, new ViewGroup.LayoutParams(-1, -1));
        search.setOnDismissListener(d -> {
            InputMethodManager imm = getSystemService(InputMethodManager.class);
            if (imm != null) imm.hideSoftInputFromWindow(field.getWindowToken(), 0);
        });
        search.show();
        Glass.hideStatusBar(search.getWindow(), prefs.statusBar());
        field.requestFocus();
    }

    private int dp(float v) { return Glass.dp(this, v); }
}
