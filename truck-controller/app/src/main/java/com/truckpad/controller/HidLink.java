package com.truckpad.controller;

import android.annotation.SuppressLint;
import android.annotation.TargetApi;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothHidDevice;
import android.bluetooth.BluetoothHidDeviceAppQosSettings;
import android.bluetooth.BluetoothHidDeviceAppSdpSettings;
import android.bluetooth.BluetoothProfile;
import android.os.Handler;
import android.os.Looper;

import java.util.concurrent.Executors;

/** Android 9+: the phone registers as a Bluetooth HID gamepad. Windows needs no software. */
@TargetApi(28)
@SuppressLint("MissingPermission")
class HidLink implements Gamepad.Link {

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

    private final Gamepad pad;
    private final BluetoothAdapter adapter;
    private final Handler main = new Handler(Looper.getMainLooper());
    private BluetoothHidDevice hid;
    private volatile BluetoothDevice host;
    private boolean registered, proxyRequested;
    private BluetoothDevice pendingConnect;

    HidLink(Gamepad pad) {
        this.pad = pad;
        this.adapter = pad.getAdapter();
    }

    @Override public boolean ready() { return registered; }
    @Override public BluetoothDevice host() { return host; }

    @Override public void start() {
        if (hid != null) { if (!registered) register(); return; }
        if (proxyRequested) return;
        proxyRequested = true;
        pad.status("Bluetooth HID start ho raha hai…", false);
        boolean ok = adapter.getProfileProxy(pad.context(), new BluetoothProfile.ServiceListener() {
            @Override public void onServiceConnected(int profile, BluetoothProfile proxy) {
                hid = (BluetoothHidDevice) proxy;
                register();
            }
            @Override public void onServiceDisconnected(int profile) {
                hid = null; proxyRequested = false; registered = false; host = null;
                pad.status("HID service band ho gayi", false);
            }
        }, BluetoothProfile.HID_DEVICE);
        if (!ok) {
            proxyRequested = false;
            pad.status("Ye phone Bluetooth HID support nahi karta – ⚙ mein 'Game phone mode' chuno", false);
        }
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
            pad.status("Register fail: " + e.getMessage(), false);
        }
    }

    @Override public void stop() {
        if (hid != null) {
            try {
                if (host != null) hid.disconnect(host);
                hid.unregisterApp();
            } catch (Exception ignored) { }
            adapter.closeProfileProxy(BluetoothProfile.HID_DEVICE, hid);
        }
        hid = null; registered = false; host = null; proxyRequested = false;
    }

    @Override public void connect(BluetoothDevice device) {
        if (hid == null || !registered) { pendingConnect = device; start(); return; }
        if (host != null && !host.equals(device)) hid.disconnect(host);
        pad.status("Connect ho raha hai: " + Gamepad.name(device) + "…", false);
        if (!hid.connect(device)) pad.status("Connect nahi hua – PC pe pairing check karo", false);
    }

    @Override public void disconnect() {
        if (hid != null && host != null) hid.disconnect(host);
    }

    @Override public void send(byte[] report) {
        BluetoothHidDevice h = hid;
        BluetoothDevice d = host;
        if (h == null || d == null) return;
        try { h.sendReport(d, REPORT_ID, report); } catch (Exception ignored) { }
    }

    private final BluetoothHidDevice.Callback callback = new BluetoothHidDevice.Callback() {
        @Override public void onAppStatusChanged(BluetoothDevice pluggedDevice, boolean reg) {
            main.post(() -> {
                registered = reg;
                if (!reg) { host = null; pad.status("HID app unregistered", false); return; }
                pad.status("Ready – PC se pair/connect karo", false);
                BluetoothDevice target = pendingConnect != null ? pendingConnect : pluggedDevice;
                pendingConnect = null;
                if (target != null) connect(target);
            });
        }

        @Override public void onConnectionStateChanged(BluetoothDevice device, int state) {
            main.post(() -> {
                if (state == BluetoothProfile.STATE_CONNECTED) {
                    host = device;
                    pad.forceResend();
                    pad.status("Connected: " + Gamepad.name(device), true);
                } else if (state == BluetoothProfile.STATE_CONNECTING) {
                    pad.status("Connecting: " + Gamepad.name(device) + "…", false);
                } else if (state == BluetoothProfile.STATE_DISCONNECTED) {
                    if (device.equals(host)) host = null;
                    pad.status(registered ? "Disconnected – dobara connect karo" : "Disconnected", false);
                }
            });
        }

        @Override public void onGetReport(BluetoothDevice device, byte type, byte id, int bufferSize) {
            if (hid != null) hid.replyReport(device, type, REPORT_ID, pad.currentReport());
        }

        @Override public void onSetReport(BluetoothDevice device, byte type, byte id, byte[] data) {
            if (hid != null) hid.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS);
        }
    };
}
