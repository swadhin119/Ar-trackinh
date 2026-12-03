package com.truckpad.controller;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothClass;
import android.bluetooth.BluetoothDevice;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.os.Bundle;
import android.text.InputType;
import android.view.Gravity;
import android.view.Surface;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

@SuppressLint("MissingPermission")
public class MainActivity extends Activity implements SensorEventListener, Gamepad.Listener, ControllerView.Listener {

    private static final int REQ_PERMS = 1, REQ_ENABLE_BT = 2, REQ_DISCOVERABLE = 3;

    private Store store;
    private Gamepad pad;
    private ControllerView view;
    private SensorManager sensors;
    private Sensor gravitySensor;
    private final float[] grav = new float[3];
    private boolean gravInit;
    private float lastTiltRad;

    private LinearLayout playBar, editBar;
    private TextView statusText;
    private View statusDot;
    private Button profileBtn;
    private float dp;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        String role = getSharedPreferences("truckpad", MODE_PRIVATE).getString("role", "");
        if (role.equals("game") && Build.VERSION.SDK_INT >= 24) {
            startActivity(new Intent(this, ReceiverActivity.class));
            finish();
            return;
        }
        dp = getResources().getDisplayMetrics().density;
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        store = new Store(this);
        pad = new Gamepad(this, this);
        view = new ControllerView(this, store, pad);
        view.setListener(this);
        view.setWidgets(store.loadLayout(store.profile));

        sensors = (SensorManager) getSystemService(SENSOR_SERVICE);
        gravitySensor = sensors.getDefaultSensor(Sensor.TYPE_GRAVITY);
        if (gravitySensor == null) gravitySensor = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(0xFF0E1014);
        root.addView(buildPlayBar(), new LinearLayout.LayoutParams(-1, (int) (40 * dp)));
        root.addView(buildEditBar(), new LinearLayout.LayoutParams(-1, (int) (40 * dp)));
        editBar.setVisibility(View.GONE);
        root.addView(view, new LinearLayout.LayoutParams(-1, 0, 1f));
        setContentView(root);
        hideSystemBars();
        if (role.isEmpty() && Build.VERSION.SDK_INT >= 24) askRole();
        else ensurePermissionsAndStart();
    }

    // ------------------------------------------------------------------ top bars

    private Button barButton(String text, View.OnClickListener l) {
        Button btn = new Button(this);
        btn.setText(text);
        btn.setAllCaps(false);
        btn.setTextColor(Color.WHITE);
        btn.setTextSize(13);
        btn.setPadding((int) (10 * dp), 0, (int) (10 * dp), 0);
        btn.setMinWidth(0);
        btn.setMinimumWidth(0);
        btn.setMinHeight(0);
        btn.setMinimumHeight(0);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xFF262A33);
        bg.setCornerRadius(8 * dp);
        btn.setBackground(bg);
        btn.setOnClickListener(l);
        return btn;
    }

    private void addToBar(LinearLayout bar, View v) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -1);
        lp.setMargins((int) (3 * dp), (int) (4 * dp), (int) (3 * dp), (int) (4 * dp));
        bar.addView(v, lp);
    }

    private View buildPlayBar() {
        playBar = new LinearLayout(this);
        playBar.setGravity(Gravity.CENTER_VERTICAL);
        playBar.setPadding((int) (8 * dp), 0, (int) (4 * dp), 0);
        statusDot = new View(this);
        GradientDrawable dot = new GradientDrawable();
        dot.setShape(GradientDrawable.OVAL);
        dot.setColor(0xFFC62828);
        statusDot.setBackground(dot);
        playBar.addView(statusDot, new LinearLayout.LayoutParams((int) (12 * dp), (int) (12 * dp)));
        statusText = new TextView(this);
        statusText.setTextColor(0xFFCCCCCC);
        statusText.setTextSize(13);
        statusText.setSingleLine(true);
        statusText.setPadding((int) (8 * dp), 0, 0, 0);
        statusText.setText("Starting…");
        playBar.addView(statusText, new LinearLayout.LayoutParams(0, -2, 1f));
        profileBtn = barButton("P" + (store.profile + 1), v -> switchProfile());
        addToBar(playBar, profileBtn);
        addToBar(playBar, barButton("🎯 Center", v -> calibrateCenter()));
        addToBar(playBar, barButton("🔗 Connect", v -> showConnectDialog()));
        addToBar(playBar, barButton("✎ Layout", v -> setEditMode(true)));
        addToBar(playBar, barButton("⚙", v -> showSettings()));
        return playBar;
    }

    private View buildEditBar() {
        editBar = new LinearLayout(this);
        editBar.setGravity(Gravity.CENTER_VERTICAL);
        editBar.setBackgroundColor(0xFF2A2210);
        editBar.setPadding((int) (8 * dp), 0, (int) (4 * dp), 0);
        TextView t = new TextView(this);
        t.setText("Drag = move · ⇲ = resize · Tap = edit");
        t.setTextColor(0xFFFFB020);
        t.setTextSize(12);
        t.setSingleLine(true);
        editBar.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        addToBar(editBar, barButton("＋ Add", v -> showAddDialog()));
        addToBar(editBar, barButton("⧉ Copy", v -> {
            Widget s = view.getSelected();
            if (s == null) { toast("Pehle koi control select karo"); return; }
            duplicate(s);
        }));
        addToBar(editBar, barButton("🗑", v -> {
            Widget s = view.getSelected();
            if (s == null) { toast("Pehle koi control select karo"); return; }
            view.getWidgets().remove(s);
            view.setWidgets(view.getWidgets());
            saveLayout();
        }));
        addToBar(editBar, barButton("⋯", v -> showLayoutMenu()));
        addToBar(editBar, barButton("✓ Done", v -> setEditMode(false)));
        return editBar;
    }

    private void setEditMode(boolean e) {
        view.setEditMode(e);
        playBar.setVisibility(e ? View.GONE : View.VISIBLE);
        editBar.setVisibility(e ? View.VISIBLE : View.GONE);
        if (!e) saveLayout();
    }

    private void saveLayout() { store.saveLayout(store.profile, view.getWidgets()); }

    private void switchProfile() {
        saveLayout();
        store.profile = (store.profile + 1) % Store.PROFILES;
        store.saveSettings();
        view.setWidgets(store.loadLayout(store.profile));
        profileBtn.setText("P" + (store.profile + 1));
        toast("Layout profile " + (store.profile + 1));
    }

    // ------------------------------------------------------------------ bluetooth

    private void ensurePermissionsAndStart() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            List<String> need = new ArrayList<>();
            for (String p : new String[]{Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE})
                if (checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) need.add(p);
            if (!need.isEmpty()) { requestPermissions(need.toArray(new String[0]), REQ_PERMS); return; }
        }
        BluetoothAdapter a = pad.getAdapter();
        if (a == null) { onStatus("Is phone mein Bluetooth nahi hai", false); return; }
        if (!a.isEnabled()) {
            startActivityForResult(new Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQ_ENABLE_BT);
            return;
        }
        pad.start(store.mode);
        if (pad.getMode() == Gamepad.MODE_HID && !store.lastDevice.isEmpty()) {
            try { pad.connect(a.getRemoteDevice(store.lastDevice)); } catch (Exception ignored) { }
        }
    }

    @Override public void onRequestPermissionsResult(int code, String[] perms, int[] res) {
        super.onRequestPermissionsResult(code, perms, res);
        if (code != REQ_PERMS) return;
        for (int r : res) if (r != PackageManager.PERMISSION_GRANTED) {
            onStatus("Bluetooth permission chahiye (Settings → Apps → TruckPad)", false);
            return;
        }
        ensurePermissionsAndStart();
    }

    @Override protected void onActivityResult(int code, int result, Intent data) {
        super.onActivityResult(code, result, data);
        if (code == REQ_ENABLE_BT) {
            if (result == RESULT_OK) ensurePermissionsAndStart();
            else onStatus("Bluetooth OFF hai", false);
        } else if (code == REQ_DISCOVERABLE && result != RESULT_CANCELED) {
            new AlertDialog.Builder(this)
                    .setTitle("PC se pair karo")
                    .setMessage("Ab game phone (ya PC) ki Bluetooth settings mein naya device pair karo.\n\n"
                            + "List mein ye phone (" + safeName() + ") select karo aur dono taraf code confirm karo.\n\n"
                            + (pad.getMode() == Gamepad.MODE_HID
                            ? "Pairing ke baad PC isse \"Game controller\" ki tarah dekhega. "
                            + "Agar auto-connect na ho to yahan 🔗 Connect → apna PC choose karo."
                            : "Pairing ke baad game phone ke TruckPad mein ye phone controller ke roop mein select karo."))
                    .setPositiveButton("OK", null).show();
        }
    }

    private String safeName() {
        try { return pad.getAdapter().getName(); } catch (Exception e) { return "phone"; }
    }

    @Override public void onStatus(String status, boolean connected) {
        statusText.setText(status);
        ((GradientDrawable) statusDot.getBackground()).setColor(
                connected ? 0xFF43A047 : (pad.isRegistered() ? 0xFFF9A825 : 0xFFC62828));
        if (connected && pad.getHost() != null && pad.getMode() == Gamepad.MODE_HID) {
            store.lastDevice = pad.getHost().getAddress();
            store.saveSettings();
        }
    }

    private void showConnectDialog() {
        BluetoothAdapter a = pad.getAdapter();
        if (a == null || !a.isEnabled()) { ensurePermissionsAndStart(); return; }
        if (!pad.isRegistered()) pad.start(store.mode);
        if (pad.getMode() == Gamepad.MODE_SPP) { showSppConnectHelp(); return; }
        List<BluetoothDevice> devices = new ArrayList<>();
        List<String> names = new ArrayList<>();
        names.add("➕ Naya PC pair karo (phone visible karo)");
        if (pad.isConnected()) names.add("✖ Disconnect " + Gamepad.name(pad.getHost()));
        int fixed = names.size();
        Set<BluetoothDevice> bonded = a.getBondedDevices();
        List<BluetoothDevice> others = new ArrayList<>();
        for (BluetoothDevice d : bonded) {
            BluetoothClass c = d.getBluetoothClass();
            if (c != null && c.getMajorDeviceClass() == BluetoothClass.Device.Major.COMPUTER) devices.add(d);
            else others.add(d);
        }
        devices.addAll(others);
        for (BluetoothDevice d : devices) {
            BluetoothClass c = d.getBluetoothClass();
            boolean pc = c != null && c.getMajorDeviceClass() == BluetoothClass.Device.Major.COMPUTER;
            names.add((pc ? "💻 " : "📱 ") + Gamepad.name(d)
                    + (d.getAddress().equals(store.lastDevice) ? "  (last)" : ""));
        }
        new AlertDialog.Builder(this)
                .setTitle("PC se connect karo")
                .setItems(names.toArray(new String[0]), (dlg, which) -> {
                    if (which == 0) {
                        requestDiscoverable();
                    } else if (which < fixed) {
                        pad.disconnect();
                        store.lastDevice = "";
                        store.saveSettings();
                    } else {
                        BluetoothDevice d = devices.get(which - fixed);
                        store.lastDevice = d.getAddress();
                        store.saveSettings();
                        pad.connect(d);
                    }
                })
                .setNegativeButton("Close", null)
                .show();
    }

    private void requestDiscoverable() {
        Intent i = new Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE);
        i.putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120);
        startActivityForResult(i, REQ_DISCOVERABLE);
    }

    /** Android 5–8 (or SPP mode): the PC receiver app connects to the phone. */
    /** First launch on Android 7+: is this the controller or the phone that runs the game? */
    private void askRole() {
        new AlertDialog.Builder(this)
                .setTitle("Ye phone kya banega?")
                .setCancelable(false)
                .setItems(new String[]{
                        "🎮 Controller (steering, pedals, buttons)",
                        "📱 Game phone (is phone pe game chalega)"}, (d, which) -> {
                    if (which == 0) {
                        getSharedPreferences("truckpad", MODE_PRIVATE).edit().putString("role", "controller").apply();
                        ensurePermissionsAndStart();
                    } else switchToGamePhone();
                }).show();
    }

    private void switchToGamePhone() {
        if (Build.VERSION.SDK_INT < 24) {
            toast("Game phone mode ke liye Android 7+ chahiye – ye phone controller hi rahega");
            return;
        }
        getSharedPreferences("truckpad", MODE_PRIVATE).edit().putString("role", "game").apply();
        pad.stop();
        startActivity(new Intent(this, ReceiverActivity.class));
        finish();
    }

    private void showSppConnectHelp() {
        String state = pad.isConnected()
                ? "✅ Connected: " + Gamepad.name(pad.getHost()) + "\n\n"
                : "⏳ Game phone ka wait ho raha hai\n\n";
        AlertDialog.Builder b = new AlertDialog.Builder(this)
                .setTitle("Game phone se connect karo")
                .setMessage(state
                        + "1. Dono phones ko normal Bluetooth settings se pair karo (ya yahan '➕ Pair' dabao, "
                        + "phir game phone ki Bluetooth settings mein is phone ko choose karo).\n\n"
                        + "2. Game phone pe bhi TruckPad install karo → 'Game phone' choose karo → "
                        + "Accessibility ON karo → controller mein is phone (" + safeName() + ") ko select karo.\n\n"
                        + "3. Game phone khud is phone se connect karega. Ye app khula rakho.\n\n"
                        + "4. Game kholo → 🎮 bubble → Mapping edit karo → markers ko game ke steering/pedal/buttons pe rakho.")
                .setPositiveButton("➕ Pair", (d, w) -> requestDiscoverable())
                .setNegativeButton("Close", null);
        if (pad.isConnected()) b.setNeutralButton("✖ Disconnect", (d, w) -> pad.disconnect());
        b.show();
    }

    // ------------------------------------------------------------------ tilt steering

    @Override public void onSensorChanged(SensorEvent e) {
        float k = e.sensor.getType() == Sensor.TYPE_GRAVITY ? 0.6f : 0.15f;
        if (!gravInit) { System.arraycopy(e.values, 0, grav, 0, 3); gravInit = true; }
        for (int i = 0; i < 3; i++) grav[i] += k * (e.values[i] - grav[i]);
        // device axes -> screen axes
        float sx, sy;
        int rot = getWindowManager().getDefaultDisplay().getRotation();
        switch (rot) {
            case Surface.ROTATION_90: sx = -grav[1]; sy = grav[0]; break;
            case Surface.ROTATION_180: sx = -grav[0]; sy = -grav[1]; break;
            case Surface.ROTATION_270: sx = grav[1]; sy = -grav[0]; break;
            default: sx = grav[0]; sy = grav[1];
        }
        // rotation of the screen around its own normal (like turning a wheel); right = positive
        lastTiltRad = (float) -Math.atan2(sx, sy);
        float rel = lastTiltRad - store.centerOffset;
        while (rel > Math.PI) rel -= 2 * Math.PI;
        while (rel < -Math.PI) rel += 2 * Math.PI;
        view.setTiltDeg((float) Math.toDegrees(rel));
    }

    @Override public void onAccuracyChanged(Sensor s, int a) { }

    private void calibrateCenter() {
        if (!store.tiltSteering) { toast("Center sirf tilt steering ke liye hai"); return; }
        store.centerOffset = lastTiltRad;
        store.saveSettings();
        toast("Center set ✔ – phone ko isi position mein seedha pakdo");
    }

    // ------------------------------------------------------------------ dialogs

    private LinearLayout dialogColumn() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        int p = (int) (18 * dp);
        col.setPadding(p, (int) (8 * dp), p, 0);
        return col;
    }

    private ScrollView scroll(View v) {
        ScrollView s = new ScrollView(this);
        s.addView(v);
        return s;
    }

    private TextView label(String s) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(13);
        t.setPadding(0, (int) (10 * dp), 0, (int) (2 * dp));
        return t;
    }

    private interface IntSink { void set(int v); }

    private void addSeek(LinearLayout col, String name, String unit, int min, int max, int value, IntSink sink) {
        TextView t = label(name + ": " + value + unit);
        col.addView(t);
        SeekBar sb = new SeekBar(this);
        sb.setMax(max - min);
        sb.setProgress(value - min);
        sb.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int p, boolean user) {
                t.setText(name + ": " + (p + min) + unit);
                sink.set(p + min);
            }
            @Override public void onStartTrackingTouch(SeekBar s) { }
            @Override public void onStopTrackingTouch(SeekBar s) { }
        });
        col.addView(sb);
    }

    private CheckBox check(LinearLayout col, String text, boolean value) {
        CheckBox c = new CheckBox(this);
        c.setText(text);
        c.setChecked(value);
        col.addView(c);
        return c;
    }

    private void showSettings() {
        LinearLayout col = dialogColumn();
        col.addView(label("Steering mode"));
        RadioGroup rg = new RadioGroup(this);
        RadioButton tilt = new RadioButton(this);
        tilt.setText("📱 Tilt – phone ko wheel ki tarah ghumao");
        tilt.setId(View.generateViewId());
        RadioButton touch = new RadioButton(this);
        touch.setText("☸ Touch – screen pe wheel ko ungli se ghumao");
        touch.setId(View.generateViewId());
        rg.addView(tilt);
        rg.addView(touch);
        rg.check(store.tiltSteering ? tilt.getId() : touch.getId());
        rg.setOnCheckedChangeListener((g, id) -> store.tiltSteering = id == tilt.getId());
        col.addView(rg);

        col.addView(label("Connection mode"));
        if (Gamepad.hidSupported()) {
            RadioGroup mg = new RadioGroup(this);
            RadioButton hidRb = new RadioButton(this);
            hidRb.setText("🎮 Direct Bluetooth gamepad (PC ya gamepad-support wale games)");
            hidRb.setId(View.generateViewId());
            RadioButton sppRb = new RadioButton(this);
            sppRb.setText("📱 Game phone mode – doosre phone pe TruckPad receiver (har game ke saath)");
            sppRb.setId(View.generateViewId());
            mg.addView(hidRb);
            mg.addView(sppRb);
            mg.check(store.mode == Gamepad.MODE_HID ? hidRb.getId() : sppRb.getId());
            mg.setOnCheckedChangeListener((g, id) -> {
                store.mode = id == hidRb.getId() ? Gamepad.MODE_HID : Gamepad.MODE_SPP;
                store.saveSettings();
                pad.start(store.mode);
            });
            col.addView(mg);
        } else {
            TextView t = label("📱 Game phone mode – Android " + Build.VERSION.RELEASE
                    + ": game wale phone pe TruckPad 'Game phone' mode mein chalao, wo is phone se connect karega.");
            t.setTextSize(12);
            col.addView(t);
        }

        addSeek(col, "Steering range (full lock)", "°", 20, 540, store.steerRange, v -> store.steerRange = v);
        addSeek(col, "Deadzone (center)", "%", 0, 20, store.deadzone, v -> store.deadzone = v);
        addSeek(col, "Sensitivity (50 = linear, kam = center pe smooth)", "", 0, 100, store.sensitivity, v -> store.sensitivity = v);
        addSeek(col, "Smoothing", "%", 0, 90, store.smoothing, v -> store.smoothing = v);
        CheckBox inv = check(col, "Steering ulta karo (invert)", store.invert);
        inv.setOnCheckedChangeListener((b, c) -> store.invert = c);
        CheckBox ac = check(col, "Touch wheel chhodne pe center pe wapas aaye", store.autoCenter);
        ac.setOnCheckedChangeListener((b, c) -> store.autoCenter = c);
        CheckBox hap = check(col, "Button dabane pe vibration", store.haptics);
        hap.setOnCheckedChangeListener((b, c) -> store.haptics = c);

        TextView help = label("Android: " + Build.VERSION.RELEASE + " · Game mein button numbers B1…B32 aur axes (X = steering, Y = gas, Z = brake, "
                + "Rx = clutch) dikhenge. ETS2 mein Options → Controls mein inhe bind karo.");
        help.setTextSize(12);
        col.addView(help);

        new AlertDialog.Builder(this)
                .setTitle("⚙ Settings")
                .setView(scroll(col))
                .setPositiveButton("Save", (d, w) -> store.saveSettings())
                .setNeutralButton("📱 Game phone mode", (d, w) -> { store.saveSettings(); switchToGamePhone(); })
                .setOnDismissListener(d -> { store.saveSettings(); hideSystemBars(); })
                .show();
    }

    private void showAddDialog() {
        new AlertDialog.Builder(this)
                .setTitle("Kya add karna hai?")
                .setItems(Widget.TYPE_NAMES, (d, which) -> {
                    Widget g = new Widget();
                    g.type = which;
                    g.x = 0.4f; g.y = 0.4f;
                    switch (which) {
                        case Widget.BUTTON:
                            g.w = 0.14f; g.h = 0.17f; g.button = nextFreeButton(); g.label = "Btn " + g.button; break;
                        case Widget.PEDAL:
                            g.w = 0.12f; g.h = 0.55f; g.axis = Gamepad.AXIS_CLUTCH; g.label = "CLUTCH"; g.color = 3; break;
                        case Widget.WHEEL:
                            g.w = 0.3f; g.h = 0.5f; break;
                        case Widget.DPAD:
                            g.w = 0.2f; g.h = 0.4f; g.label = ""; break;
                        case Widget.SLIDER:
                            g.w = 0.3f; g.h = 0.12f; g.axis = Gamepad.AXIS_AUX1; g.label = "Look"; break;
                    }
                    g.x = Math.min(g.x, 1 - g.w); g.y = Math.min(g.y, 1 - g.h);
                    view.getWidgets().add(g);
                    saveLayout();
                    onWidgetEdit(g);
                }).show();
    }

    private int nextFreeButton() {
        boolean[] used = new boolean[33];
        for (Widget g : view.getWidgets()) if (g.type == Widget.BUTTON && g.button >= 1 && g.button <= 32) used[g.button] = true;
        for (int i = 1; i <= 32; i++) if (!used[i]) return i;
        return 32;
    }

    private void duplicate(Widget s) {
        Widget c = s.copy();
        c.x = Math.min(1 - c.w, c.x + 0.03f);
        c.y = Math.min(1 - c.h, c.y + 0.03f);
        if (c.type == Widget.BUTTON) c.button = nextFreeButton();
        view.getWidgets().add(c);
        saveLayout();
    }

    private Spinner spinner(String[] items, int sel) {
        Spinner sp = new Spinner(this);
        ArrayAdapter<String> ad = new ArrayAdapter<>(this, android.R.layout.simple_spinner_item, items);
        ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        sp.setAdapter(ad);
        sp.setSelection(Math.max(0, Math.min(items.length - 1, sel)));
        return sp;
    }

    @Override public void onWidgetEdit(Widget g) {
        LinearLayout col = dialogColumn();
        col.addView(label("Type: " + Widget.TYPE_NAMES[g.type]));

        EditText name = null;
        if (g.type != Widget.WHEEL) {
            col.addView(label("Naam (label)"));
            name = new EditText(this);
            name.setText(g.label);
            name.setSingleLine(true);
            name.setInputType(InputType.TYPE_CLASS_TEXT);
            col.addView(name);
        }

        Spinner btnSp = null, axisSp = null, colorSp;
        CheckBox toggle = null, digital = null, spring = null;
        if (g.type == Widget.BUTTON) {
            String[] nums = new String[32];
            for (int i = 0; i < 32; i++) nums[i] = "Button " + (i + 1);
            col.addView(label("Gamepad button number (game mein yahi dikhega)"));
            btnSp = spinner(nums, g.button - 1);
            col.addView(btnSp);
            toggle = check(col, "Toggle (ek tap = ON, dusra tap = OFF)", g.toggle);
        }
        String[] axisNames = new String[Gamepad.AXIS_COUNT - 1];
        System.arraycopy(Gamepad.AXIS_NAMES, 1, axisNames, 0, axisNames.length);
        if (g.type == Widget.PEDAL || g.type == Widget.SLIDER) {
            col.addView(label("Axis"));
            axisSp = spinner(axisNames, g.axis - 1);
            col.addView(axisSp);
        }
        if (g.type == Widget.PEDAL) digital = check(col, "Digital (touch karte hi 100%)", g.digital);
        if (g.type == Widget.SLIDER) spring = check(col, "Chhodne pe center pe wapas aaye", g.springBack);
        if (g.type == Widget.WHEEL) {
            TextView t = label("Steering wheel: Tilt mode mein ye sirf angle dikhata hai, "
                    + "Touch mode mein ise ungli se ghumao. Mode ⚙ Settings mein badlo.");
            col.addView(t);
        }
        col.addView(label("Color"));
        colorSp = spinner(Widget.COLOR_NAMES, g.color);
        col.addView(colorSp);

        final EditText fName = name;
        final Spinner fBtn = btnSp, fAxis = axisSp;
        final CheckBox fToggle = toggle, fDigital = digital, fSpring = spring;
        new AlertDialog.Builder(this)
                .setTitle("Control edit karo")
                .setView(scroll(col))
                .setPositiveButton("Save", (d, w) -> {
                    if (fName != null) g.label = fName.getText().toString();
                    if (fBtn != null) g.button = fBtn.getSelectedItemPosition() + 1;
                    if (fToggle != null) g.toggle = fToggle.isChecked();
                    if (fAxis != null) g.axis = fAxis.getSelectedItemPosition() + 1;
                    if (fDigital != null) g.digital = fDigital.isChecked();
                    if (fSpring != null) g.springBack = fSpring.isChecked();
                    g.color = colorSp.getSelectedItemPosition();
                    saveLayout();
                })
                .setNeutralButton("🗑 Delete", (d, w) -> {
                    view.getWidgets().remove(g);
                    view.setWidgets(view.getWidgets());
                    saveLayout();
                })
                .setNegativeButton("Cancel", null)
                .setOnDismissListener(d -> hideSystemBars())
                .show();
    }

    @Override public void onLayoutChanged() { saveLayout(); }

    private void showLayoutMenu() {
        String[] items = {"↺ Default truck layout wapas lao", "🧹 Sab hata do (khali layout)",
                "📤 Layout copy karo (clipboard)", "📥 Layout paste karo (clipboard se)"};
        new AlertDialog.Builder(this).setTitle("Layout P" + (store.profile + 1))
                .setItems(items, (d, which) -> {
                    ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                    switch (which) {
                        case 0: view.setWidgets(Store.defaultLayout()); saveLayout(); break;
                        case 1: view.setWidgets(new ArrayList<>()); saveLayout(); break;
                        case 2:
                            cm.setPrimaryClip(ClipData.newPlainText("TruckPad layout", store.exportLayout(view.getWidgets())));
                            toast("Layout clipboard mein copy ho gaya");
                            break;
                        case 3:
                            try {
                                ClipData clip = cm.getPrimaryClip();
                                String s = clip == null ? "" : String.valueOf(clip.getItemAt(0).coerceToText(this));
                                view.setWidgets(Store.parseLayout(s));
                                saveLayout();
                                toast("Layout import ho gaya");
                            } catch (Exception e) {
                                toast("Clipboard mein sahi layout nahi mila");
                            }
                            break;
                    }
                }).show();
    }

    private void toast(String s) { Toast.makeText(this, s, Toast.LENGTH_SHORT).show(); }

    // ------------------------------------------------------------------ lifecycle

    private void hideSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) {
                c.hide(WindowInsets.Type.systemBars());
                c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
        }
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemBars();
    }

    @Override protected void onResume() {
        super.onResume();
        if (gravitySensor != null) sensors.registerListener(this, gravitySensor, SensorManager.SENSOR_DELAY_GAME);
    }

    @Override protected void onPause() {
        super.onPause();
        sensors.unregisterListener(this);
        pad.releaseAll();
        saveLayout();
    }

    @Override protected void onDestroy() {
        pad.stop();
        super.onDestroy();
    }

    @Override public void onBackPressed() {
        if (view.isEditMode()) { setEditMode(false); return; }
        super.onBackPressed();
    }
}
