package com.truckpad.controller;

import android.annotation.SuppressLint;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.content.Context;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import java.util.Arrays;

/**
 * Controller state + report loop. The report is sent over one of two links:
 *  - {@link HidLink} (Android 9+): phone is a real Bluetooth HID gamepad, no PC software.
 *  - {@link SppLink} (Android 5+): Bluetooth serial (SPP) to TruckPad on the game phone
 *    (ReceiverService), which turns the input into touches on the game.
 *
 * Report (17 bytes): 32 buttons (4 bytes) | hat (low 4 bits, 8 = centre) |
 * 6 signed 16-bit axes: X steering, Y throttle, Z brake, Rx clutch, Ry aux1, Rz aux2.
 */
@SuppressLint("MissingPermission")
public class Gamepad {

    public static final int AXIS_STEER = 0, AXIS_THROTTLE = 1, AXIS_BRAKE = 2,
            AXIS_CLUTCH = 3, AXIS_AUX1 = 4, AXIS_AUX2 = 5, AXIS_COUNT = 6;
    public static final String[] AXIS_NAMES = {
            "X – Steering", "Y – Throttle", "Z – Brake", "Rx – Clutch", "Ry – Aux 1", "Rz – Aux 2"};
    public static final int HAT_CENTER = 8;
    public static final int REPORT_LEN = 17;

    public static final int MODE_HID = 0, MODE_SPP = 1;

    public interface Listener {
        void onStatus(String status, boolean connected);
    }

    /** A transport that carries the report to the PC. */
    interface Link {
        void start();
        void stop();
        void connect(BluetoothDevice d);
        void disconnect();
        boolean ready();
        BluetoothDevice host();
        void send(byte[] report);
    }

    public static boolean hidSupported() { return Build.VERSION.SDK_INT >= 28; }

    private final Context ctx;
    private final BluetoothAdapter adapter;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Listener listener;
    private Link link;
    private int mode = -1;

    private int buttons;
    private int hat = HAT_CENTER;
    private final float[] axes = new float[AXIS_COUNT];

    private final byte[] report = new byte[REPORT_LEN];
    private final byte[] lastSent = new byte[REPORT_LEN];
    private long lastSendTime;

    @SuppressWarnings("deprecation")
    public Gamepad(Context ctx, Listener listener) {
        this.ctx = ctx.getApplicationContext();
        this.listener = listener;
        adapter = BluetoothAdapter.getDefaultAdapter();
        resetAxes();
    }

    public BluetoothAdapter getAdapter() { return adapter; }
    public int getMode() { return mode; }
    public boolean isConnected() { return link != null && link.host() != null; }
    public boolean isRegistered() { return link != null && link.ready(); }
    public BluetoothDevice getHost() { return link == null ? null : link.host(); }
    Context context() { return ctx; }

    private void resetAxes() {
        Arrays.fill(axes, 0f);
        axes[AXIS_THROTTLE] = -1f;
        axes[AXIS_BRAKE] = -1f;
        axes[AXIS_CLUTCH] = -1f;
    }

    // ---------------------------------------------------------------- lifecycle

    /** Starts (or switches to) the given mode. HID falls back to SPP below Android 9. */
    public void start(int wantedMode) {
        if (adapter == null) { status("Is phone mein Bluetooth nahi hai", false); return; }
        if (!adapter.isEnabled()) { status("Bluetooth ON karo", false); return; }
        int m = (wantedMode == MODE_HID && hidSupported()) ? MODE_HID : MODE_SPP;
        if (link != null && m == mode) { link.start(); return; }
        if (link != null) link.stop();
        mode = m;
        link = m == MODE_HID ? new HidLink(this) : new SppLink(this);
        link.start();
        main.removeCallbacks(loop);
        main.post(loop);
    }

    public void stop() {
        main.removeCallbacks(loop);
        if (link != null) link.stop();
        link = null;
        mode = -1;
    }

    public void connect(BluetoothDevice d) { if (link != null) link.connect(d); }
    public void disconnect() { if (link != null) link.disconnect(); }

    /** Called by links (any thread). */
    void status(String s, boolean connected) { main.post(() -> listener.onStatus(s, connected)); }

    void forceResend() { synchronized (report) { Arrays.fill(lastSent, (byte) 0x7F); } }

    byte[] currentReport() {
        synchronized (report) { buildReport(); return report.clone(); }
    }

    // ---------------------------------------------------------------- state

    public void setButton(int index, boolean down) {
        if (index < 1 || index > 32) return;
        int bit = 1 << (index - 1);
        buttons = down ? (buttons | bit) : (buttons & ~bit);
    }

    public void setHat(int h) { hat = h; }

    public void setAxis(int axis, float v) {
        if (axis < 0 || axis >= AXIS_COUNT) return;
        axes[axis] = Math.max(-1f, Math.min(1f, v));
    }

    public float getAxis(int axis) { return axes[axis]; }

    public void releaseAll() { buttons = 0; hat = HAT_CENTER; float s = axes[0]; resetAxes(); axes[0] = s; }

    private void buildReport() {
        report[0] = (byte) buttons;
        report[1] = (byte) (buttons >> 8);
        report[2] = (byte) (buttons >> 16);
        report[3] = (byte) (buttons >> 24);
        report[4] = (byte) (hat & 0x0F);
        for (int i = 0; i < AXIS_COUNT; i++) {
            int v = Math.round(axes[i] * 32767f);
            report[5 + i * 2] = (byte) v;
            report[6 + i * 2] = (byte) (v >> 8);
        }
    }

    // send on change, max ~125 Hz, keep-alive every 250 ms
    private final Runnable loop = new Runnable() {
        @Override public void run() {
            main.postDelayed(this, 8);
            Link l = link;
            if (l == null || l.host() == null) return;
            byte[] toSend = null;
            synchronized (report) {
                buildReport();
                long now = System.currentTimeMillis();
                if (!Arrays.equals(report, lastSent) || now - lastSendTime > 250) {
                    System.arraycopy(report, 0, lastSent, 0, REPORT_LEN);
                    lastSendTime = now;
                    toSend = report.clone();
                }
            }
            if (toSend != null) l.send(toSend);
        }
    };

    public static String name(BluetoothDevice d) {
        if (d == null) return "?";
        try {
            String n = d.getName();
            return n == null ? d.getAddress() : n;
        } catch (SecurityException e) {
            return d.getAddress();
        }
    }
}
