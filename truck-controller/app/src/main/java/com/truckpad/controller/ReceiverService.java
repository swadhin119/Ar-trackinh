package com.truckpad.controller;

import android.accessibilityservice.AccessibilityService;
import android.annotation.SuppressLint;
import android.annotation.TargetApi;
import android.app.AlertDialog;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothSocket;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.PixelFormat;
import android.graphics.Point;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.ContextThemeWrapper;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;
import android.widget.TextView;

import java.io.IOException;
import java.io.InputStream;

/**
 * Game-phone side. Connects to the controller phone over Bluetooth serial and turns the
 * controller input into touches on the game (Truckers of Europe 3 or any other game).
 */
@TargetApi(24)
@SuppressLint("MissingPermission")
public class ReceiverService extends AccessibilityService {

    public interface UiListener {
        void onReceiverStatus(String status, boolean connected);
        void onInput(String text);
    }

    static ReceiverService instance;
    static UiListener ui;
    static String lastStatus = "Service band hai";
    static boolean lastConnected;

    private final Handler main = new Handler(Looper.getMainLooper());
    private WindowManager wm;
    private Mapping mapping;
    private TouchEngine engine;
    private TextView bubble;
    private WindowManager.LayoutParams bubbleLp;
    private MapEditorView editor;
    private volatile boolean running;
    private volatile BluetoothSocket socket;
    private Thread btThread;
    private boolean paused;
    private long lastFrameAt;
    private long lastUiAt;
    private Mapping.Input lastInput = new Mapping.Input();

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("truckpad_rx", MODE_PRIVATE); }

    @Override protected void onServiceConnected() {
        super.onServiceConnected();
        if (Build.VERSION.SDK_INT < 24) return;
        instance = this;
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        mapping = new Mapping(this);
        engine = new TouchEngine(this);
        updateScreen();
        addBubble();
        running = true;
        btThread = new Thread(this::btLoop, "TruckPad-RX");
        btThread.start();
        main.post(failsafe);
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent event) { }
    @Override public void onInterrupt() { }

    @Override public void onDestroy() {
        shutdown();
        super.onDestroy();
    }

    @Override public boolean onUnbind(android.content.Intent intent) {
        shutdown();
        return super.onUnbind(intent);
    }

    private void shutdown() {
        if (!running && instance == null) return;
        running = false;
        closeSocket();
        main.removeCallbacksAndMessages(null);
        if (engine != null) engine.releaseAll();
        try { if (bubble != null) wm.removeView(bubble); } catch (Exception ignored) { }
        try { if (editor != null) wm.removeView(editor); } catch (Exception ignored) { }
        bubble = null; editor = null;
        instance = null;
        status("Service band hai", false);
    }

    // ------------------------------------------------------------------ bluetooth

    public static void reconnect() {
        ReceiverService s = instance;
        if (s != null) s.closeSocket();
    }

    private void closeSocket() {
        BluetoothSocket s = socket;
        socket = null;
        if (s != null) try { s.close(); } catch (IOException ignored) { }
    }

    private void btLoop() {
        while (running) {
            String addr = prefs(this).getString("ctrl", "");
            @SuppressWarnings("deprecation")
            BluetoothAdapter a = BluetoothAdapter.getDefaultAdapter();
            if (addr.isEmpty()) { status("TruckPad app mein controller phone select karo", false); sleep(1500); continue; }
            if (a == null || !a.isEnabled()) { status("Bluetooth ON karo", false); sleep(2000); continue; }
            BluetoothSocket s = null;
            try {
                BluetoothDevice d = a.getRemoteDevice(addr);
                String name = Gamepad.name(d);
                status("Connecting: " + name + "…", false);
                s = d.createRfcommSocketToServiceRecord(SppLink.SPP_UUID);
                try { a.cancelDiscovery(); } catch (Exception ignored) { }
                s.connect();
                socket = s;
                status("Connected ✔ " + name, true);
                readFrames(s.getInputStream());
            } catch (IOException | SecurityException | IllegalArgumentException e) {
                if (running) status("Controller nahi mila – controller phone pe TruckPad khula hai? Retry…", false);
            } finally {
                if (s != null) try { s.close(); } catch (IOException ignored) { }
                socket = null;
                main.post(() -> { if (engine != null) engine.releaseAll(); });
            }
            sleep(2000);
        }
    }

    private void readFrames(InputStream in) throws IOException {
        byte[] buf = new byte[256];
        byte[] f = new byte[20];
        int pos = 0;
        while (running) {
            int n = in.read(buf);
            if (n < 0) throw new IOException("closed");
            for (int i = 0; i < n; i++) {
                byte b = buf[i];
                if (pos == 0) {
                    if (b == (byte) 0xA5) f[pos++] = b;
                } else if (pos == 1) {
                    if (b == 0x5A) f[pos++] = b;
                    else pos = b == (byte) 0xA5 ? 1 : 0;
                } else {
                    f[pos++] = b;
                    if (pos == f.length) {
                        pos = 0;
                        int sum = 0;
                        for (int k = 2; k < 19; k++) sum += f[k] & 0xFF;
                        if ((byte) sum == f[19]) {
                            Mapping.Input input = Mapping.Input.parse(f, 2);
                            main.post(() -> onInput(input));
                        }
                    }
                }
            }
        }
    }

    private void onInput(Mapping.Input in) {
        lastFrameAt = System.currentTimeMillis();
        lastInput = in;
        if (engine != null && editor == null && !paused) {
            Point p = updateScreen();
            engine.setWanted(mapping.compute(in, p.x, p.y));
        }
        if (ui != null && lastFrameAt - lastUiAt > 100) {
            lastUiAt = lastFrameAt;
            ui.onInput(in.describe());
        }
    }

    /** If the controller goes silent (keep-alive is every 250 ms) lift every finger. */
    private final Runnable failsafe = new Runnable() {
        @Override public void run() {
            main.postDelayed(this, 300);
            if (engine != null && System.currentTimeMillis() - lastFrameAt > 1000) engine.releaseAll();
        }
    };

    private static void sleep(long ms) {
        try { Thread.sleep(ms); } catch (InterruptedException ignored) { }
    }

    private void status(String s, boolean connected) {
        main.post(() -> {
            lastStatus = s;
            lastConnected = connected;
            if (bubble != null) {
                ((GradientDrawable) bubble.getBackground()).setColor(
                        paused ? 0xCC757575 : connected ? 0xCC2E7D32 : 0xCCC62828);
            }
            if (ui != null) ui.onReceiverStatus(s, connected);
        });
    }

    @SuppressWarnings("deprecation")
    private Point updateScreen() {
        Point p = new Point();
        wm.getDefaultDisplay().getRealSize(p);
        if (engine != null) engine.setScreen(p.x, p.y);
        if (editor != null) editor.setScreen(p.x, p.y);
        return p;
    }

    // ------------------------------------------------------------------ floating bubble

    private WindowManager.LayoutParams overlayParams(int w, int h) {
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(w, h,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        if (Build.VERSION.SDK_INT >= 28)
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        lp.gravity = Gravity.TOP | Gravity.START;
        return lp;
    }

    @SuppressLint("ClickableViewAccessibility")
    private void addBubble() {
        float dp = getResources().getDisplayMetrics().density;
        bubble = new TextView(this);
        bubble.setText("🎮");
        bubble.setTextSize(20);
        bubble.setGravity(Gravity.CENTER);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(0xCCC62828);
        bg.setStroke((int) (2 * dp), 0xFFFFFFFF);
        bubble.setBackground(bg);
        int size = (int) (46 * dp);
        bubbleLp = overlayParams(size, size);
        SharedPreferences sp = prefs(this);
        bubbleLp.x = sp.getInt("bx", (int) (8 * dp));
        bubbleLp.y = sp.getInt("by", (int) (120 * dp));
        bubble.setOnTouchListener(new View.OnTouchListener() {
            float dx, dy, sx, sy;
            boolean moved;
            @Override public boolean onTouch(View v, MotionEvent e) {
                switch (e.getActionMasked()) {
                    case MotionEvent.ACTION_DOWN:
                        sx = e.getRawX(); sy = e.getRawY(); dx = bubbleLp.x; dy = bubbleLp.y; moved = false;
                        return true;
                    case MotionEvent.ACTION_MOVE:
                        if (Math.hypot(e.getRawX() - sx, e.getRawY() - sy) > 10 * dp) moved = true;
                        if (moved) {
                            bubbleLp.x = (int) (dx + e.getRawX() - sx);
                            bubbleLp.y = (int) (dy + e.getRawY() - sy);
                            wm.updateViewLayout(bubble, bubbleLp);
                        }
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (moved) {
                            prefs(ReceiverService.this).edit().putInt("bx", bubbleLp.x).putInt("by", bubbleLp.y).apply();
                            updateLiftPoint();
                        } else showMenu();
                        return true;
                }
                return false;
            }
        });
        wm.addView(bubble, bubbleLp);
        updateLiftPoint();
        status(lastStatus, lastConnected);
    }

    private void updateLiftPoint() {
        float half = 23 * getResources().getDisplayMetrics().density;
        engine.setLiftPoint(bubbleLp.x + half, bubbleLp.y + half);
    }

    private AlertDialog.Builder dialog() {
        return new AlertDialog.Builder(new ContextThemeWrapper(this, android.R.style.Theme_Material_Dialog_Alert));
    }

    private void show(AlertDialog.Builder b) {
        AlertDialog d = b.create();
        if (d.getWindow() != null) d.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY);
        d.show();
    }

    private void showMenu() {
        String[] items = {
                "✎ Mapping edit karo (markers game ke controls pe rakho)",
                paused ? "▶ Controller chalu karo" : "⏸ Controller pause karo",
                "🔄 Controller phone se dobara connect karo",
                "📊 Live input dekho"};
        show(dialog().setTitle("TruckPad · " + lastStatus)
                .setItems(items, (d, which) -> {
                    switch (which) {
                        case 0: openEditor(); break;
                        case 1:
                            paused = !paused;
                            engine.setEnabled(!paused);
                            status(lastStatus, lastConnected);
                            break;
                        case 2: reconnect(); break;
                        case 3: show(dialog().setTitle("Live input").setMessage(lastInput.describe())
                                .setPositiveButton("OK", null)); break;
                    }
                })
                .setNegativeButton("Close", null));
    }

    // ------------------------------------------------------------------ mapping editor

    public static boolean openEditorFromApp() {
        ReceiverService s = instance;
        if (s == null) return false;
        s.main.post(s::openEditor);
        return true;
    }

    private void openEditor() {
        if (editor != null) return;
        engine.releaseAll();
        mapping.load();
        editor = new MapEditorView(this, mapping, new MapEditorView.Listener() {
            @Override public void onAdd() { showAddMenu(); }
            @Override public void onSave() { mapping.save(); closeEditor(); }
            @Override public void onCancel() { mapping.load(); closeEditor(); }
            @Override public void onTargetTap(Mapping.Target t) { showTargetMenu(t); }
        });
        WindowManager.LayoutParams lp = overlayParams(WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT);
        wm.addView(editor, lp);
        updateScreen();
        bubble.setVisibility(View.GONE);
    }

    private void closeEditor() {
        if (editor != null) try { wm.removeView(editor); } catch (Exception ignored) { }
        editor = null;
        if (bubble != null) bubble.setVisibility(View.VISIBLE);
    }

    private void addTarget(int src, int n) {
        Mapping.Target t = Mapping.t(src, n, 0.5f, 0.5f);
        if (src == Mapping.SRC_WHEEL) t.r = 0.10f;
        if (src == Mapping.SRC_SLIDER) t.r = 0.12f;
        mapping.targets.add(t);
        if (editor != null) editor.invalidate();
    }

    private void showAddMenu() {
        String[] items = {"🔘 Controller button (B1–B32)", "🦶 Gas pedal", "🦶 Brake pedal", "🦶 Clutch pedal",
                "☸ Steering wheel (gol ghumane wala)", "↔ Steering slider (left-right drag)",
                "◀ Steer left button", "▶ Steer right button", "✚ D-pad direction"};
        show(dialog().setTitle("Kya add karna hai?").setItems(items, (d, which) -> {
            switch (which) {
                case 0: pickButton(); break;
                case 1: addTarget(Mapping.SRC_PEDAL, Gamepad.AXIS_THROTTLE); break;
                case 2: addTarget(Mapping.SRC_PEDAL, Gamepad.AXIS_BRAKE); break;
                case 3: addTarget(Mapping.SRC_PEDAL, Gamepad.AXIS_CLUTCH); break;
                case 4: addTarget(Mapping.SRC_WHEEL, 0); break;
                case 5: addTarget(Mapping.SRC_SLIDER, 0); break;
                case 6: addTarget(Mapping.SRC_STEER_LEFT, 0); break;
                case 7: addTarget(Mapping.SRC_STEER_RIGHT, 0); break;
                case 8:
                    show(dialog().setItems(Mapping.HAT_NAMES, (d2, dir) -> addTarget(Mapping.SRC_HAT, dir)));
                    break;
            }
        }));
    }

    private void pickButton() {
        String[] names = new String[32];
        for (int i = 0; i < 32; i++) {
            Mapping.Target t = Mapping.t(Mapping.SRC_BUTTON, i + 1, 0, 0);
            names[i] = t.label();
        }
        show(dialog().setTitle("Controller ka kaunsa button?").setItems(names,
                (d, which) -> addTarget(Mapping.SRC_BUTTON, which + 1)));
    }

    private void showTargetMenu(Mapping.Target t) {
        if (t.src == Mapping.SRC_WHEEL) {
            String[] items = {"Full lock = 90° ghumao", "Full lock = 180° ghumao", "Full lock = 270° ghumao",
                    "Full lock = 360° ghumao", "Full lock = 450° ghumao", "🗑 Delete"};
            int[] deg = {90, 180, 270, 360, 450};
            show(dialog().setTitle("Steering wheel – game ke wheel ko kitna ghumana hai?").setItems(items, (d, w) -> {
                if (w < deg.length) t.deg = deg[w]; else mapping.targets.remove(t);
                if (editor != null) editor.invalidate();
            }));
            return;
        }
        show(dialog().setTitle(t.label())
                .setItems(new String[]{"🗑 Delete"}, (d, w) -> {
                    mapping.targets.remove(t);
                    if (editor != null) editor.invalidate();
                })
                .setNegativeButton("Close", null));
    }
}
