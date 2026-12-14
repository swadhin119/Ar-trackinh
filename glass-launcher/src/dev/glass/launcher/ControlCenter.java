// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.app.Activity;
import android.app.Dialog;
import android.app.Notification;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ClipDrawable;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraManager;
import android.media.AudioManager;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.service.notification.StatusBarNotification;
import android.text.TextUtils;
import android.text.format.DateUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextClock;
import android.widget.TextView;
import android.widget.Toast;

import java.util.List;

/**
 * The pull-down panel: quick toggles, brightness and volume, the battery, and the phone's
 * notifications, on frosted blue glass. Toggles Android keeps for itself open its own panel.
 */
final class ControlCenter implements NotifService.Listener {
    private final Activity a;
    private final Prefs prefs;
    private final Glass.Palette pal;
    private final Dialog dialog;
    private final LinearLayout panel;
    private LinearLayout notes;
    private String torchId;
    private boolean torchOn;
    private CameraManager.TorchCallback torchCallback;
    private TextView torchLabel;
    private View torchButton;

    ControlCenter(Activity activity, Prefs prefs) {
        a = activity;
        this.prefs = prefs;
        pal = prefs.palette();
        dialog = new Dialog(a, android.R.style.Theme_Translucent_NoTitleBar);
        Window w = dialog.getWindow();
        w.setLayout(-1, -1);
        w.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS | WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION);
        w.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        w.setStatusBarColor(Color.TRANSPARENT);
        w.setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= 30) w.setDecorFitsSystemWindows(false);
        else w.getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN);
        boolean blur = Build.VERSION.SDK_INT >= 31 && !prefs.smooth()
                && a.getSystemService(WindowManager.class).isCrossWindowBlurEnabled();
        if (blur) {
            w.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND);
            w.getAttributes().setBlurBehindRadius(dp(40));
        }

        FrameLayout scrim = new FrameLayout(a);
        GradientDrawable shade = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                new int[] {Glass.alpha(pal.top, blur ? 0x99 : 0xE0), Glass.alpha(pal.bottom, blur ? 0x80 : 0xD0)});
        scrim.setBackground(shade);
        scrim.setOnClickListener(v -> dismiss());

        ScrollView scroll = new ScrollView(a);
        scroll.setClipToPadding(false);
        scroll.setVerticalScrollBarEnabled(false);
        panel = new LinearLayout(a);
        scroll.addView(panel, new FrameLayout.LayoutParams(-1, -2));
        scrim.addView(scroll, new FrameLayout.LayoutParams(-1, -1));
        // Swipe up on empty glass to close.
        scroll.setOnTouchListener(new View.OnTouchListener() {
            float y0;
            @Override public boolean onTouch(View v, MotionEvent e) {
                if (e.getActionMasked() == MotionEvent.ACTION_DOWN) y0 = e.getY();
                else if (e.getActionMasked() == MotionEvent.ACTION_UP && scroll.getScrollY() == 0
                        && y0 - e.getY() > dp(120)) dismiss();
                return false;
            }
        });
        dialog.setContentView(scrim, new ViewGroup.LayoutParams(-1, -1));
        dialog.setOnDismissListener(d -> {
            NotifService.setListener(null);
            CameraManager cm = a.getSystemService(CameraManager.class);
            if (torchCallback != null && cm != null) cm.unregisterTorchCallback(torchCallback);
        });
        build(scrim);
    }

    void show(int topInset) {
        panel.setPadding(panel.getPaddingLeft(), topInset + dp(28), panel.getPaddingRight(), dp(40));
        dialog.show();
        Glass.hideStatusBar(dialog.getWindow(), prefs.statusBar());
        if (!prefs.smooth()) {
            panel.setAlpha(0f);
            panel.setTranslationY(-dp(60));
            panel.animate().alpha(1f).translationY(0).setDuration(260)
                    .setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
        }
    }

    void dismiss() {
        if (!dialog.isShowing()) return;
        if (prefs.smooth()) { dialog.dismiss(); return; }
        panel.animate().alpha(0f).translationY(-dp(50)).setDuration(180).withEndAction(dialog::dismiss).start();
    }

    boolean showing() { return dialog.isShowing(); }

    private void build(View root) {
        int width = a.getResources().getDisplayMetrics().widthPixels;
        boolean wide = width >= dp(700);
        panel.setOrientation(wide ? LinearLayout.HORIZONTAL : LinearLayout.VERTICAL);
        int side = wide ? dp(36) : dp(16);
        panel.setPadding(side, 0, side, 0);
        // A tap on the glass between cards closes the panel; the cards keep their own taps.
        panel.setOnClickListener(v -> dismiss());

        LinearLayout controls = new LinearLayout(a);
        controls.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams cl = wide ? new LinearLayout.LayoutParams(dp(380), -2)
                : new LinearLayout.LayoutParams(-1, -2);
        panel.addView(controls, cl);

        // Clock header.
        TextClock time = new TextClock(a);
        time.setFormat12Hour("h:mm");
        time.setFormat24Hour("H:mm");
        text(time, 44, Typeface.create("sans-serif-light", Typeface.NORMAL), Color.WHITE);
        TextClock date = new TextClock(a);
        date.setFormat12Hour("EEEE, d MMMM");
        date.setFormat24Hour("EEEE, d MMMM");
        text(date, 15, Typeface.create("sans-serif-medium", Typeface.NORMAL), 0xD9FFFFFF);
        controls.addView(date);
        controls.addView(time);

        // Toggles.
        LinearLayout tiles = card(controls);
        tiles.setOrientation(LinearLayout.VERTICAL);
        LinearLayout row1 = row(tiles), row2 = row(tiles);
        boolean wifi = onWifi();
        tile(row1, "Wi-Fi", "wifi", wifi, v -> panelOrSettings(
                Build.VERSION.SDK_INT >= 29 ? Settings.Panel.ACTION_WIFI : null, Settings.ACTION_WIFI_SETTINGS));
        tile(row1, "Internet", "data", onCellular(), v -> panelOrSettings(
                Build.VERSION.SDK_INT >= 29 ? Settings.Panel.ACTION_INTERNET_CONNECTIVITY : null, Settings.ACTION_WIRELESS_SETTINGS));
        tile(row1, "Bluetooth", "bt", false, v -> open(new Intent(Settings.ACTION_BLUETOOTH_SETTINGS)));
        setupTorch();
        torchButton = tile(row2, "Torch", "torch", torchOn, v -> toggleTorch());
        tile(row2, "Rotate", "rotate", autoRotate(), v -> toggleRotation(v));
        tile(row2, "Airplane", "plane", airplane(), v -> open(new Intent(Settings.ACTION_AIRPLANE_MODE_SETTINGS)));

        // Sliders.
        LinearLayout sliders = card(controls);
        sliders.setOrientation(LinearLayout.VERTICAL);
        slider(sliders, "Brightness", brightness(), 255, this::setBrightness);
        AudioManager am = a.getSystemService(AudioManager.class);
        int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
        slider(sliders, "Volume", am.getStreamVolume(AudioManager.STREAM_MUSIC), max, v -> {
            try { am.setStreamVolume(AudioManager.STREAM_MUSIC, v, 0); } catch (SecurityException ignored) { }
        });

        // Battery.
        LinearLayout batt = card(controls);
        batt.setOrientation(LinearLayout.HORIZONTAL);
        batt.setGravity(Gravity.CENTER_VERTICAL);
        BatteryView ring = new BatteryView(a);
        ring.configure(BatteryView.Style.RING, prefs.batteryTint(), pal, false, true);
        batt.addView(ring);
        LinearLayout bt = new LinearLayout(a);
        bt.setOrientation(LinearLayout.VERTICAL);
        bt.setPadding(dp(16), 0, 0, 0);
        TextView bTitle = new TextView(a), bSub = new TextView(a);
        text(bTitle, 17, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
        text(bSub, 13.5f, Typeface.DEFAULT, 0xCCFFFFFF);
        Intent b = BatteryView.sticky(a);
        int lv = b == null ? -1 : Math.round(b.getIntExtra("level", 0) * 100f / Math.max(1, b.getIntExtra("scale", 100)));
        int st = b == null ? -1 : b.getIntExtra("status", -1);
        boolean chg = st == android.os.BatteryManager.BATTERY_STATUS_CHARGING;
        bTitle.setText("Battery " + (lv < 0 ? "" : lv + "%"));
        bSub.setText(chg ? "Charging" : st == android.os.BatteryManager.BATTERY_STATUS_FULL ? "Fully charged" : "On battery");
        bt.addView(bTitle);
        bt.addView(bSub);
        batt.addView(bt);

        // Notifications.
        LinearLayout right = new LinearLayout(a);
        right.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams rl = wide ? new LinearLayout.LayoutParams(0, -2, 1f) : new LinearLayout.LayoutParams(-1, -2);
        if (wide) rl.leftMargin = dp(28);
        else rl.topMargin = dp(8);
        panel.addView(right, rl);
        LinearLayout head = new LinearLayout(a);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(6), wide ? dp(26) : dp(8), dp(6), dp(10));
        TextView h = new TextView(a);
        h.setText("Notifications");
        text(h, 22, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
        head.addView(h, new LinearLayout.LayoutParams(0, -2, 1f));
        TextView clear = new TextView(a);
        clear.setText("Clear all");
        text(clear, 14, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
        clear.setBackground(Glass.panel(a, 14, pal, false));
        clear.setPadding(dp(14), dp(6), dp(14), dp(6));
        clear.setOnClickListener(v -> NotifService.dismissAll());
        head.addView(clear);
        right.addView(head);
        notes = new LinearLayout(a);
        notes.setOrientation(LinearLayout.VERTICAL);
        right.addView(notes);
        clear.setVisibility(NotifService.allowed(a) ? View.VISIBLE : View.GONE);
        NotifService.setListener(this);
        onNotificationsChanged();
    }

    @Override
    public void onNotificationsChanged() {
        if (notes == null) return;
        notes.removeAllViews();
        if (!NotifService.allowed(a)) {
            LinearLayout c = card(notes);
            c.setOrientation(LinearLayout.VERTICAL);
            TextView t = new TextView(a);
            t.setText("Show notifications here");
            text(t, 16, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
            TextView s = new TextView(a);
            s.setText("Allow Notification access for Glass Launcher. They stay on this tablet.");
            text(s, 13.5f, Typeface.DEFAULT, 0xCCFFFFFF);
            TextView go = new TextView(a);
            go.setText("Allow");
            text(go, 14.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
            go.setBackground(Glass.circle(a, pal, true));
            GradientDrawable pill = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, new int[] {pal.glow1, pal.accent});
            pill.setCornerRadius(dp(16));
            go.setBackground(pill);
            go.setPadding(dp(18), dp(7), dp(18), dp(7));
            LinearLayout.LayoutParams gl = new LinearLayout.LayoutParams(-2, -2);
            gl.topMargin = dp(10);
            c.addView(t);
            c.addView(s);
            c.addView(go, gl);
            c.setOnClickListener(v -> open(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
            return;
        }
        List<StatusBarNotification> list = NotifService.current();
        if (list.isEmpty()) {
            TextView none = new TextView(a);
            none.setText("No new notifications");
            text(none, 15, Typeface.DEFAULT, 0xB3FFFFFF);
            none.setGravity(Gravity.CENTER);
            none.setPadding(0, dp(30), 0, dp(30));
            notes.addView(none);
            return;
        }
        PackageManager pm = a.getPackageManager();
        for (StatusBarNotification n : list) notes.addView(noteCard(n, pm));
    }

    private View noteCard(StatusBarNotification n, PackageManager pm) {
        Notification x = n.getNotification();
        LinearLayout c = new LinearLayout(a);
        c.setOrientation(LinearLayout.HORIZONTAL);
        c.setBackground(Glass.panel(a, 22, pal, prefs.darkGlass()));
        c.setPadding(dp(14), dp(12), dp(10), dp(12));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = dp(10);
        c.setLayoutParams(lp);

        ImageView icon = new ImageView(a);
        int size = dp(38);
        try {
            icon.setImageBitmap(Apps.draw(pm.getApplicationIcon(n.getPackageName()), size));
        } catch (PackageManager.NameNotFoundException e) {
            icon.setImageDrawable(pm.getDefaultActivityIcon());
        }
        c.addView(icon, new LinearLayout.LayoutParams(size, size));

        LinearLayout texts = new LinearLayout(a);
        texts.setOrientation(LinearLayout.VERTICAL);
        texts.setPadding(dp(12), 0, dp(6), 0);
        String app;
        try { app = pm.getApplicationLabel(pm.getApplicationInfo(n.getPackageName(), 0)).toString(); }
        catch (PackageManager.NameNotFoundException e) { app = n.getPackageName(); }
        TextView meta = new TextView(a);
        meta.setText(app.toUpperCase(java.util.Locale.ROOT) + "  ·  "
                + DateUtils.getRelativeTimeSpanString(n.getPostTime(), System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS));
        text(meta, 11.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL), 0xB3FFFFFF);
        texts.addView(meta);
        CharSequence title = x.extras.getCharSequence(Notification.EXTRA_TITLE);
        CharSequence body = x.extras.getCharSequence(Notification.EXTRA_TEXT);
        if (title != null) {
            TextView t = new TextView(a);
            t.setText(title);
            t.setSingleLine(true);
            t.setEllipsize(TextUtils.TruncateAt.END);
            text(t, 15.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
            texts.addView(t);
        }
        if (body != null) {
            TextView t = new TextView(a);
            t.setText(body);
            t.setMaxLines(2);
            t.setEllipsize(TextUtils.TruncateAt.END);
            text(t, 14, Typeface.DEFAULT, 0xE6FFFFFF);
            texts.addView(t);
        }
        c.addView(texts, new LinearLayout.LayoutParams(0, -2, 1f));

        if (n.isClearable()) {
            TextView close = new TextView(a);
            close.setText("✕");
            close.setGravity(Gravity.CENTER);
            text(close, 13, Typeface.DEFAULT_BOLD, Color.WHITE);
            close.setBackground(Glass.circle(a, pal, false));
            close.setOnClickListener(v -> NotifService.dismiss(n));
            c.addView(close, new LinearLayout.LayoutParams(dp(28), dp(28)));
        }
        c.setOnClickListener(v -> {
            PendingIntent pi = x.contentIntent;
            if (pi != null) {
                try {
                    pi.send();
                    if ((x.flags & Notification.FLAG_AUTO_CANCEL) != 0) NotifService.dismiss(n);
                } catch (PendingIntent.CanceledException ignored) { }
            }
            dismiss();
        });
        return c;
    }

    // ---- Toggles ---------------------------------------------------------------------------

    private boolean onWifi() { return transport(NetworkCapabilities.TRANSPORT_WIFI); }
    private boolean onCellular() { return transport(NetworkCapabilities.TRANSPORT_CELLULAR); }

    private boolean transport(int t) {
        try {
            ConnectivityManager cm = a.getSystemService(ConnectivityManager.class);
            Network n = cm.getActiveNetwork();
            NetworkCapabilities c = n == null ? null : cm.getNetworkCapabilities(n);
            return c != null && c.hasTransport(t);
        } catch (RuntimeException e) {
            return false;
        }
    }

    private boolean airplane() {
        return Settings.Global.getInt(a.getContentResolver(), Settings.Global.AIRPLANE_MODE_ON, 0) == 1;
    }

    private boolean autoRotate() {
        return Settings.System.getInt(a.getContentResolver(), Settings.System.ACCELEROMETER_ROTATION, 0) == 1;
    }

    private void toggleRotation(View tile) {
        if (!Settings.System.canWrite(a)) { askWriteSettings(); return; }
        boolean on = !autoRotate();
        Settings.System.putInt(a.getContentResolver(), Settings.System.ACCELEROMETER_ROTATION, on ? 1 : 0);
        light(tile, on);
    }

    private void setupTorch() {
        CameraManager cm = a.getSystemService(CameraManager.class);
        if (cm == null) return;
        try {
            for (String id : cm.getCameraIdList()) {
                Boolean flash = cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE);
                if (Boolean.TRUE.equals(flash)) { torchId = id; break; }
            }
        } catch (Exception ignored) { }
        if (torchId == null) return;
        torchCallback = new CameraManager.TorchCallback() {
            @Override public void onTorchModeChanged(String id, boolean on) {
                if (id.equals(torchId)) { torchOn = on; if (torchButton != null) light(torchButton, on); }
            }
        };
        cm.registerTorchCallback(torchCallback, null);
    }

    private void toggleTorch() {
        if (torchId == null) { Toast.makeText(a, "No flashlight on this tablet", Toast.LENGTH_SHORT).show(); return; }
        try {
            a.getSystemService(CameraManager.class).setTorchMode(torchId, !torchOn);
        } catch (Exception e) {
            Toast.makeText(a, "The flashlight is in use", Toast.LENGTH_SHORT).show();
        }
    }

    private int brightness() {
        return Settings.System.getInt(a.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 128);
    }

    private void setBrightness(int v) {
        v = Math.max(4, v);
        // This window at once; the whole system where allowed.
        WindowManager.LayoutParams lp = dialog.getWindow().getAttributes();
        lp.screenBrightness = v / 255f;
        dialog.getWindow().setAttributes(lp);
        if (Settings.System.canWrite(a)) {
            Settings.System.putInt(a.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS_MODE,
                    Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL);
            Settings.System.putInt(a.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, v);
        }
    }

    private boolean askedWrite;

    private void askWriteSettings() {
        if (askedWrite) return;
        askedWrite = true;
        Toast.makeText(a, "Allow \"Modify system settings\" for rotation and brightness", Toast.LENGTH_LONG).show();
        open(new Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, Uri.parse("package:" + a.getPackageName())));
    }

    private void panelOrSettings(String panelAction, String settingsAction) {
        open(new Intent(panelAction != null ? panelAction : settingsAction));
    }

    private void open(Intent i) {
        try {
            a.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } catch (RuntimeException e) {
            Toast.makeText(a, "Not available on this tablet", Toast.LENGTH_SHORT).show();
        }
    }

    // ---- Pieces ----------------------------------------------------------------------------

    private LinearLayout card(LinearLayout parent) {
        LinearLayout c = new LinearLayout(a);
        c.setBackground(Glass.panel(a, 26, pal, prefs.darkGlass()));
        c.setPadding(dp(16), dp(16), dp(16), dp(16));
        c.setClickable(true);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = dp(14);
        parent.addView(c, lp);
        return c;
    }

    private LinearLayout row(LinearLayout parent) {
        LinearLayout r = new LinearLayout(a);
        r.setOrientation(LinearLayout.HORIZONTAL);
        parent.addView(r, new LinearLayout.LayoutParams(-1, -2));
        return r;
    }

    private View tile(LinearLayout row, String label, String glyph, boolean on, View.OnClickListener click) {
        LinearLayout t = new LinearLayout(a);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setGravity(Gravity.CENTER_HORIZONTAL);
        t.setPadding(0, dp(4), 0, dp(6));
        GlyphView g = new GlyphView(a, glyph);
        g.setBackground(Glass.circle(a, pal, on));
        g.setTag(on);
        t.addView(g, new LinearLayout.LayoutParams(dp(54), dp(54)));
        TextView l = new TextView(a);
        l.setText(label);
        l.setGravity(Gravity.CENTER);
        text(l, 12, Typeface.create("sans-serif-medium", Typeface.NORMAL), 0xE6FFFFFF);
        LinearLayout.LayoutParams ll = new LinearLayout.LayoutParams(-2, -2);
        ll.topMargin = dp(6);
        t.addView(l, ll);
        t.setOnClickListener(click);
        row.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        return t;
    }

    private void light(View tile, boolean on) {
        View g = ((ViewGroup) tile).getChildAt(0);
        g.setBackground(Glass.circle(a, pal, on));
    }

    interface IntSink { void set(int v); }

    private void slider(LinearLayout parent, String label, int value, int max, IntSink sink) {
        FrameLayout f = new FrameLayout(a);
        LinearLayout.LayoutParams fl = new LinearLayout.LayoutParams(-1, dp(48));
        if (parent.getChildCount() > 0) fl.topMargin = dp(12);
        parent.addView(f, fl);
        SeekBar s = new SeekBar(a);
        s.setMax(max);
        s.setProgress(value);
        s.setPadding(0, 0, 0, 0);
        s.setThumb(new ColorDrawable(Color.TRANSPARENT));
        s.setSplitTrack(false);
        GradientDrawable track = new GradientDrawable();
        track.setColor(0x33FFFFFF);
        track.setCornerRadius(dp(24));
        GradientDrawable fill = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT,
                new int[] {pal.accent, pal.glow1});
        fill.setCornerRadius(dp(24));
        Drawable progress = new ClipDrawable(fill, Gravity.START, ClipDrawable.HORIZONTAL);
        LayerDrawable layers = new LayerDrawable(new Drawable[] {track, progress});
        layers.setId(0, android.R.id.background);
        layers.setId(1, android.R.id.progress);
        s.setProgressDrawable(layers);
        s.setMinimumHeight(dp(48));
        if (Build.VERSION.SDK_INT >= 29) { s.setMinHeight(dp(48)); s.setMaxHeight(dp(48)); }
        f.addView(s, new FrameLayout.LayoutParams(-1, -1));
        TextView l = new TextView(a);
        l.setText(label);
        text(l, 14.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL), Color.WHITE);
        FrameLayout.LayoutParams ll = new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER_VERTICAL | Gravity.START);
        ll.leftMargin = dp(18);
        f.addView(l, ll);
        s.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar b, int v, boolean user) { if (user) sink.set(v); }
            @Override public void onStartTrackingTouch(SeekBar b) {
                if (label.equals("Brightness") && !Settings.System.canWrite(a)) askWriteSettings();
            }
            @Override public void onStopTrackingTouch(SeekBar b) { }
        });
    }

    private void text(TextView t, float sp, Typeface face, int color) {
        t.setTextColor(color);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(face);
        t.setShadowLayer(dp(2), 0, dp(0.5f), 0x4D000000);
    }

    private int dp(float v) { return Glass.dp(a, v); }

    /** Simple white line icons for the toggles, drawn rather than taken from any icon set. */
    static final class GlyphView extends View {
        private final String kind;
        private final android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        private final android.graphics.RectF r = new android.graphics.RectF();
        private final android.graphics.Path path = new android.graphics.Path();

        GlyphView(Context c, String kind) {
            super(c);
            this.kind = kind;
            p.setColor(Color.WHITE);
            p.setStrokeCap(android.graphics.Paint.Cap.ROUND);
            p.setStrokeJoin(android.graphics.Paint.Join.ROUND);
        }

        @Override
        protected void onDraw(android.graphics.Canvas c) {
            float w = getWidth(), h = getHeight(), cx = w / 2, cy = h / 2, s = Math.min(w, h) * 0.22f;
            p.setStyle(android.graphics.Paint.Style.STROKE);
            p.setStrokeWidth(Math.max(2f, s * 0.22f));
            path.reset();
            switch (kind) {
                case "wifi":
                    for (int i = 1; i <= 3; i++) {
                        float rad = s * 0.55f * i;
                        r.set(cx - rad, cy + s * 0.9f - rad, cx + rad, cy + s * 0.9f + rad);
                        c.drawArc(r, -135, 90, false, p);
                    }
                    break;
                case "data":
                    path.moveTo(cx - s * 0.5f, cy + s);
                    path.lineTo(cx - s * 0.5f, cy - s);
                    path.moveTo(cx - s, cy - s * 0.5f);
                    path.lineTo(cx - s * 0.5f, cy - s);
                    path.lineTo(cx, cy - s * 0.5f);
                    path.moveTo(cx + s * 0.5f, cy - s);
                    path.lineTo(cx + s * 0.5f, cy + s);
                    path.moveTo(cx, cy + s * 0.5f);
                    path.lineTo(cx + s * 0.5f, cy + s);
                    path.lineTo(cx + s, cy + s * 0.5f);
                    c.drawPath(path, p);
                    break;
                case "bt":
                    path.moveTo(cx - s * 0.6f, cy - s * 0.5f);
                    path.lineTo(cx + s * 0.6f, cy + s * 0.5f);
                    path.lineTo(cx, cy + s * 1.1f);
                    path.lineTo(cx, cy - s * 1.1f);
                    path.lineTo(cx + s * 0.6f, cy - s * 0.5f);
                    path.lineTo(cx - s * 0.6f, cy + s * 0.5f);
                    c.drawPath(path, p);
                    break;
                case "torch":
                    path.moveTo(cx - s * 0.7f, cy - s);
                    path.lineTo(cx + s * 0.7f, cy - s);
                    path.lineTo(cx + s * 0.35f, cy - s * 0.2f);
                    path.lineTo(cx + s * 0.35f, cy + s * 1.1f);
                    path.lineTo(cx - s * 0.35f, cy + s * 1.1f);
                    path.lineTo(cx - s * 0.35f, cy - s * 0.2f);
                    path.close();
                    c.drawPath(path, p);
                    break;
                case "rotate":
                    r.set(cx - s, cy - s, cx + s, cy + s);
                    c.drawArc(r, -60, 290, false, p);
                    path.moveTo(cx + s * 0.55f, cy - s * 1.25f);
                    path.lineTo(cx + s * 0.55f, cy - s * 0.75f);
                    path.lineTo(cx + s * 1.05f, cy - s * 0.75f);
                    c.drawPath(path, p);
                    break;
                default:  // plane
                    p.setStyle(android.graphics.Paint.Style.FILL);
                    path.moveTo(cx, cy - s * 1.2f);
                    path.lineTo(cx + s * 0.2f, cy - s * 0.3f);
                    path.lineTo(cx + s * 1.2f, cy + s * 0.2f);
                    path.lineTo(cx + s * 1.2f, cy + s * 0.45f);
                    path.lineTo(cx + s * 0.2f, cy + s * 0.2f);
                    path.lineTo(cx + s * 0.15f, cy + s * 0.8f);
                    path.lineTo(cx + s * 0.5f, cy + s * 1.1f);
                    path.lineTo(cx - s * 0.5f, cy + s * 1.1f);
                    path.lineTo(cx - s * 0.15f, cy + s * 0.8f);
                    path.lineTo(cx - s * 0.2f, cy + s * 0.2f);
                    path.lineTo(cx - s * 1.2f, cy + s * 0.45f);
                    path.lineTo(cx - s * 1.2f, cy + s * 0.2f);
                    path.lineTo(cx - s * 0.2f, cy - s * 0.3f);
                    path.close();
                    c.drawPath(path, p);
            }
        }
    }
}
