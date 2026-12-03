package com.truckpad.controller;

import android.annotation.SuppressLint;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothHidDevice;
import android.bluetooth.BluetoothHidDeviceAppQosSettings;
import android.bluetooth.BluetoothHidDeviceAppSdpSettings;
import android.bluetooth.BluetoothManager;
import android.bluetooth.BluetoothProfile;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;

import java.util.Arrays;
import java.util.List;
import java.util.concurrent.Executors;

/**
 * Turns the phone into a standard Bluetooth HID gamepad (Android 9+ BluetoothHidDevice).
 * Windows / Linux see it as a normal "game controller" – no driver or PC app needed.
 *
 * Report (ID 1, 17 bytes):
 *   32 buttons (4 bytes) | hat switch (4 bit) + padding (4 bit) | 6 axes, signed 16 bit:
 *   X = steering, Y = throttle, Z = brake, Rx = clutch, Ry = aux 1, Rz = aux 2
 */
@SuppressLint("MissingPermission")
public class HidGamepad {

    public static final int AXIS_STEER = 0, AXIS_THROTTLE = 1, AXIS_BRAKE = 2,
            AXIS_CLUTCH = 3, AXIS_AUX1 = 4, AXIS_AUX2 = 5, AXIS_COUNT = 6;
    public static final String[] AXIS_NAMES = {
            "X – Steering", "Y – Throttle", "Z – Brake", "Rx – Clutch", "Ry – Aux 1", "Rz – Aux 2"};
    public static final int HAT_CENTER = 8; // null state

    private static final byte REPORT_ID = 1;

    private static final byte[] DESCRIPTOR = {
            0x05, 0x01,                    // Usage Page (Generic Desktop)
            0x09, 0x05,                    // Usage (Game Pad)
            (byte) 0xA1, 0x01,             // Collection (Application)
            (byte) 0x85, REPORT_ID,        //   Report ID (1)
            0x05, 0x09,                    //   Usage Page (Button)
            0x19, 0x01, 0x29, 0x20,        //   Usage Min 1 .. Max 32
            0x15, 0x00, 0x25, 0x01,        //   Logical 0..1
            0x75, 0x01, (byte) 0x95, 0x20, //   Size 1, Count 32
            (byte) 0x81, 0x02,             //   Input (Data,Var,Abs)
            0x05, 0x01,                    //   Usage Page (Generic Desktop)
            0x09, 0x39,                    //   Usage (Hat switch)
            0x15, 0x00, 0x25, 0x07,        //   Logical 0..7
            0x35, 0x00, 0x46, 0x3B, 0x01,  //   Physical 0..315
            0x65, 0x14,                    //   Unit (Degrees)
            0x75, 0x04, (byte) 0x95, 0x01, //   Size 4, Count 1
            (byte) 0x81, 0x42,             //   Input (Data,Var,Abs,Null)
            0x65, 0x00,                    //   Unit (None)
            0x35, 0x00, 0x45, 0x00,        //   Physical reset
            0x75, 0x04, (byte) 0x95, 0x01, //   padding 4 bit
            (byte) 0x81, 0x03,             //   Input (Const)
            0x09, 0x30, 0x09, 0x31, 0x09, 0x32, // X, Y, Z
            0x09, 0x33, 0x09, 0x34, 0x09, 0x35, // Rx, Ry, Rz
            0x16, 0x01, (byte) 0x80,       //   Logical Min -32767
            0x26, (byte) 0xFF, 0x7F,       //   Logical Max 32767
            0x75, 0x10, (byte) 0x95, 0x06, //   Size 16, Count 6
            (byte) 0x81, 0x02,             //   Input (Data,Var,Abs)
            (byte) 0xC0                    // End Collection
    };

    public interface Listener {
        void onStatus(String status, boolean connected);
    }

    private final Context ctx;
    private final BluetoothAdapter adapter;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Listener listener;

    private BluetoothHidDevice hid;
    private BluetoothDevice host;
    private boolean registered, proxyRequested;
    private BluetoothDevice pendingConnect;

    // live state (written from UI thread, sent by the report loop)
    private int buttons;
    private int hat = HAT_CENTER;
    private final float[] axes = new float[AXIS_COUNT]; // -1..1

    private final byte[] report = new byte[17];
    private final byte[] lastSent = new byte[17];
    private long lastSendTime;

    public HidGamepad(Context ctx, Listener listener) {
        this.ctx = ctx.getApplicationContext();
        this.listener = listener;
        BluetoothManager bm = (BluetoothManager) ctx.getSystemService(Context.BLUETOOTH_SERVICE);
        adapter = bm == null ? null : bm.getAdapter();
        resetAxes();
    }

    public BluetoothAdapter getAdapter() { return adapter; }
    public boolean isConnected() { return host != null; }
    public boolean isRegistered() { return registered; }
    public BluetoothDevice getHost() { return host; }

    private void resetAxes() {
        Arrays.fill(axes, 0f);
        // pedals rest at -1 (fully released) – works with ETS2 "full range" axes
        axes[AXIS_THROTTLE] = -1f;
        axes[AXIS_BRAKE] = -1f;
        axes[AXIS_CLUTCH] = -1f;
    }

    // ---------------------------------------------------------------- lifecycle

    public void start() {
        if (adapter == null) { status("Is phone mein Bluetooth nahi hai", false); return; }
        if (!adapter.isEnabled()) { status("Bluetooth ON karo", false); return; }
        if (hid != null) { if (!registered) register(); return; }
        if (proxyRequested) return;
        proxyRequested = true;
        status("Bluetooth HID start ho raha hai…", false);
        boolean ok = adapter.getProfileProxy(ctx, new BluetoothProfile.ServiceListener() {
            @Override public void onServiceConnected(int profile, BluetoothProfile proxy) {
                hid = (BluetoothHidDevice) proxy;
                register();
            }
            @Override public void onServiceDisconnected(int profile) {
                hid = null; proxyRequested = false; registered = false; host = null;
                status("HID service band ho gayi", false);
            }
        }, BluetoothProfile.HID_DEVICE);
        if (!ok) { proxyRequested = false; status("Ye phone Bluetooth HID support nahi karta", false); return; }
        main.removeCallbacks(loop);
        loop.run();
    }

    private void register() {
        if (hid == null) return;
        BluetoothHidDeviceAppSdpSettings sdp = new BluetoothHidDeviceAppSdpSettings(
                "TruckPad Wheel", "Bluetooth steering wheel / gamepad", "TruckPad",
                BluetoothHidDevice.SUBCLASS2_GAMEPAD, DESCRIPTOR);
        BluetoothHidDeviceAppQosSettings qos = new BluetoothHidDeviceAppQosSettings(
                BluetoothHidDeviceAppQosSettings.SERVICE_BEST_EFFORT, 800, 9, 0, 11250,
                BluetoothHidDeviceAppQosSettings.MAX);
        try {
            hid.registerApp(sdp, null, qos, Executors.newSingleThreadExecutor(), callback);
        } catch (Exception e) {
            status("Register fail: " + e.getMessage(), false);
        }
    }

    public void stop() {
        main.removeCallbacks(loop);
        if (hid != null) {
            try {
                if (host != null) hid.disconnect(host);
                hid.unregisterApp();
            } catch (Exception ignored) { }
            adapter.closeProfileProxy(BluetoothProfile.HID_DEVICE, hid);
        }
        hid = null; registered = false; host = null; proxyRequested = false;
    }

    /** Connect to an already-paired PC. */
    public void connect(BluetoothDevice device) {
        if (hid == null || !registered) { pendingConnect = device; start(); return; }
        if (host != null && !host.equals(device)) hid.disconnect(host);
        status("Connect ho raha hai: " + name(device) + "…", false);
        if (!hid.connect(device)) status("Connect nahi hua – PC pe pairing check karo", false);
    }

    public void disconnect() {
        if (hid != null && host != null) hid.disconnect(host);
    }

    public List<BluetoothDevice> connectedDevices() {
        return hid == null ? List.of() : hid.getConnectedDevices();
    }

    private final BluetoothHidDevice.Callback callback = new BluetoothHidDevice.Callback() {
        @Override public void onAppStatusChanged(BluetoothDevice pluggedDevice, boolean reg) {
            main.post(() -> {
                registered = reg;
                if (!reg) { host = null; status("HID app unregistered", false); return; }
                status("Ready – PC se pair/connect karo", false);
                BluetoothDevice target = pendingConnect != null ? pendingConnect : pluggedDevice;
                pendingConnect = null;
                if (target != null) connect(target);
            });
        }

        @Override public void onConnectionStateChanged(BluetoothDevice device, int state) {
            main.post(() -> {
                if (state == BluetoothProfile.STATE_CONNECTED) {
                    host = device;
                    Arrays.fill(lastSent, (byte) 0x7F); // force a fresh report
                    status("Connected: " + name(device), true);
                } else if (state == BluetoothProfile.STATE_CONNECTING) {
                    status("Connecting: " + name(device) + "…", false);
                } else if (state == BluetoothProfile.STATE_DISCONNECTED) {
                    if (device.equals(host)) host = null;
                    status(registered ? "Disconnected – dobara connect karo" : "Disconnected", false);
                }
            });
        }

        @Override public void onGetReport(BluetoothDevice device, byte type, byte id, int bufferSize) {
            byte[] r;
            synchronized (report) { buildReport(); r = report.clone(); }
            if (hid != null) hid.replyReport(device, type, REPORT_ID, r);
        }

        @Override public void onSetReport(BluetoothDevice device, byte type, byte id, byte[] data) {
            if (hid != null) hid.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS);
        }
    };

    // ---------------------------------------------------------------- state

    public void setButton(int index /* 1..32 */, boolean down) {
        if (index < 1 || index > 32) return;
        int bit = 1 << (index - 1);
        buttons = down ? (buttons | bit) : (buttons & ~bit);
    }

    public boolean isButtonDown(int index) {
        return index >= 1 && index <= 32 && (buttons & (1 << (index - 1))) != 0;
    }

    public void setHat(int h) { hat = h; }

    public void setAxis(int axis, float v) {
        if (axis < 0 || axis >= AXIS_COUNT) return;
        axes[axis] = Math.max(-1f, Math.min(1f, v));
    }

    public float getAxis(int axis) { return axes[axis]; }

    /** Releases everything (used when entering edit mode / pausing). */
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

    // send at most every 8 ms (~125 Hz), only on change; keep-alive every 250 ms
    private final Runnable loop = new Runnable() {
        @Override public void run() {
            main.postDelayed(this, 8);
            if (hid == null || host == null) return;
            byte[] toSend = null;
            synchronized (report) {
                buildReport();
                long now = System.currentTimeMillis();
                if (!Arrays.equals(report, lastSent) || now - lastSendTime > 250) {
                    System.arraycopy(report, 0, lastSent, 0, report.length);
                    lastSendTime = now;
                    toSend = report.clone();
                }
            }
            if (toSend != null) {
                try { hid.sendReport(host, REPORT_ID, toSend); } catch (Exception ignored) { }
            }
        }
    };

    private void status(String s, boolean connected) {
        main.post(() -> listener.onStatus(s, connected));
    }

    public static String name(BluetoothDevice d) {
        try {
            String n = d.getName();
            return n == null ? d.getAddress() : n;
        } catch (SecurityException e) {
            return d.getAddress();
        }
    }
}
