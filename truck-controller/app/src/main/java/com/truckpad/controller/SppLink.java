package com.truckpad.controller;

import android.annotation.SuppressLint;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothServerSocket;
import android.bluetooth.BluetoothSocket;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Android 5+: Bluetooth serial (SPP / RFCOMM) server. TruckPad on the game phone
 * (ReceiverService) connects to it and turns the frames into touches on the game.
 *
 * Frame: 0xA5 0x5A | 17-byte report | checksum (sum of report bytes & 0xFF)  = 20 bytes
 */
@SuppressLint("MissingPermission")
class SppLink implements Gamepad.Link {

    static final UUID SPP_UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB");

    private final Gamepad pad;
    private final BluetoothAdapter adapter;
    private final ExecutorService writer = Executors.newSingleThreadExecutor();
    private volatile boolean running;
    private volatile BluetoothServerSocket server;
    private volatile BluetoothSocket socket;
    private volatile OutputStream out;
    private volatile BluetoothDevice host;
    private Thread acceptThread;

    SppLink(Gamepad pad) {
        this.pad = pad;
        this.adapter = pad.getAdapter();
    }

    @Override public boolean ready() { return running; }
    @Override public BluetoothDevice host() { return host; }

    @Override public void start() {
        if (running) return;
        running = true;
        acceptThread = new Thread(this::acceptLoop, "TruckPad-SPP");
        acceptThread.start();
    }

    private void acceptLoop() {
        while (running) {
            try {
                if (server == null) server = adapter.listenUsingRfcommWithServiceRecord("TruckPad", SPP_UUID);
                pad.status("Game phone ka wait… (game phone pe TruckPad receiver ON karo)", false);
                BluetoothSocket s = server.accept();
                if (!running) { s.close(); break; }
                socket = s;
                out = s.getOutputStream();
                host = s.getRemoteDevice();
                pad.forceResend();
                pad.status("Connected: " + Gamepad.name(host), true);
                // block here reading until the PC disconnects
                InputStream in = s.getInputStream();
                byte[] buf = new byte[64];
                while (running && in.read(buf) >= 0) { /* PC sends nothing important */ }
            } catch (IOException e) {
                if (!running) break;
                if (server == null) {
                    pad.status("Bluetooth serial start nahi hua: " + e.getMessage(), false);
                    sleep(2000);
                }
            } finally {
                closeSocket();
            }
            if (running) pad.status("Disconnected – game phone dobara connect karega…", false);
            sleep(300);
        }
    }

    private static void sleep(long ms) {
        try { Thread.sleep(ms); } catch (InterruptedException ignored) { }
    }

    private void closeSocket() {
        host = null;
        out = null;
        BluetoothSocket s = socket;
        socket = null;
        if (s != null) try { s.close(); } catch (IOException ignored) { }
    }

    @Override public void stop() {
        running = false;
        closeSocket();
        BluetoothServerSocket ss = server;
        server = null;
        if (ss != null) try { ss.close(); } catch (IOException ignored) { }
        writer.shutdownNow();
    }

    @Override public void connect(BluetoothDevice d) { /* the PC connects to us */ }

    @Override public void disconnect() { closeSocket(); }

    @Override public void send(byte[] report) {
        final OutputStream o = out;
        if (o == null) return;
        final byte[] frame = new byte[report.length + 3];
        frame[0] = (byte) 0xA5;
        frame[1] = 0x5A;
        int sum = 0;
        for (int i = 0; i < report.length; i++) { frame[2 + i] = report[i]; sum += report[i] & 0xFF; }
        frame[frame.length - 1] = (byte) sum;
        try {
            writer.execute(() -> {
                try { o.write(frame); o.flush(); } catch (IOException e) { closeSocket(); }
            });
        } catch (Exception ignored) { }
    }
}
