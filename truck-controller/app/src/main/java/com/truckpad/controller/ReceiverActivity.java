package com.truckpad.controller;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.List;

/** Game phone: setup + status. The real work happens in {@link ReceiverService}. */
@SuppressLint("MissingPermission")
public class ReceiverActivity extends Activity implements ReceiverService.UiListener {

    private TextView status, accState, ctrlState, live;
    private Button accBtn;
    private float dp;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        int p = (int) (16 * dp);
        col.setPadding(p, p, p, p);

        TextView title = text("📱 Game phone (receiver)", 22);
        col.addView(title);
        col.addView(text("Is phone pe game (Truckers of Europe 3) chalega. Doosra phone TruckPad controller hoga. "
                + "Controller ke steering, pedal aur buttons yahan game ki screen pe touch ban jayenge.", 14));

        status = text("", 16);
        status.setPadding(0, (int) (14 * dp), 0, (int) (6 * dp));
        col.addView(status);

        col.addView(step("1️⃣ Accessibility ON karo"));
        accState = text("", 13);
        col.addView(accState);
        accBtn = button("Accessibility settings kholo", v -> {
            startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
            Toast.makeText(this, "List mein 'TruckPad Game Receiver' → ON", Toast.LENGTH_LONG).show();
        });
        col.addView(accBtn);

        col.addView(step("2️⃣ Controller phone choose karo"));
        col.addView(text("Dono phone pehle normal Bluetooth settings se pair kar lo. Controller phone pe TruckPad "
                + "khula rakho.", 13));
        ctrlState = text("", 13);
        col.addView(ctrlState);
        col.addView(button("Controller phone select karo", v -> pickController()));
        col.addView(button("🔄 Dobara connect karo", v -> ReceiverService.reconnect()));

        col.addView(step("3️⃣ Game ke controls pe markers set karo"));
        col.addView(text("Game kholo → screen pe 🎮 bubble dabao → 'Mapping edit karo'. Har marker (Steering, GAS, "
                + "BRAKE, buttons) ko drag karke game ke usi control ke upar rakho → ✓ Save.\n"
                + "Game mein steering type 'Steering wheel' rakho (ya 'Slider' / 'Buttons' – tab editor mein "
                + "wahi add karo).", 13));
        col.addView(button("Mapping editor abhi kholo", v -> {
            if (!ReceiverService.openEditorFromApp())
                Toast.makeText(this, "Pehle Accessibility ON karo", Toast.LENGTH_SHORT).show();
        }));

        col.addView(step("📊 Live input"));
        live = text("–", 14);
        live.setTypeface(android.graphics.Typeface.MONOSPACE);
        col.addView(live);

        col.addView(step(""));
        col.addView(button("🎮 Is phone ko controller banao", v -> {
            getSharedPreferences("truckpad", MODE_PRIVATE).edit().putString("role", "controller").apply();
            startActivity(new Intent(this, MainActivity.class));
            finish();
        }));

        ScrollView sv = new ScrollView(this);
        sv.addView(col);
        setContentView(sv);

        if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)
                != PackageManager.PERMISSION_GRANTED)
            requestPermissions(new String[]{Manifest.permission.BLUETOOTH_CONNECT}, 1);
    }

    private TextView text(String s, int size) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(size);
        return t;
    }

    private TextView step(String s) {
        TextView t = text(s, 17);
        t.setPadding(0, (int) (18 * dp), 0, (int) (4 * dp));
        t.setTextColor(0xFFFFB020);
        return t;
    }

    private Button button(String s, android.view.View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setGravity(Gravity.CENTER);
        b.setOnClickListener(l);
        return b;
    }

    @Override protected void onResume() {
        super.onResume();
        ReceiverService.ui = this;
        refresh();
    }

    @Override protected void onPause() {
        super.onPause();
        if (ReceiverService.ui == this) ReceiverService.ui = null;
    }

    private void refresh() {
        boolean on = ReceiverService.instance != null;
        accState.setText(on ? "✅ ON hai" : "❌ OFF hai – neeche button dabao, 'TruckPad Game Receiver' ON karo");
        accBtn.setText(on ? "Accessibility settings" : "Accessibility settings kholo");
        String addr = ReceiverService.prefs(this).getString("ctrl", "");
        String name = addr;
        BluetoothAdapter a = adapter();
        if (!addr.isEmpty() && a != null) {
            try { name = Gamepad.name(a.getRemoteDevice(addr)); } catch (Exception ignored) { }
        }
        ctrlState.setText(addr.isEmpty() ? "Abhi koi controller select nahi hai" : "Selected: " + name);
        onReceiverStatus(on ? ReceiverService.lastStatus : "Accessibility service OFF hai", ReceiverService.lastConnected && on);
    }

    @SuppressWarnings("deprecation")
    private BluetoothAdapter adapter() { return BluetoothAdapter.getDefaultAdapter(); }

    private void pickController() {
        BluetoothAdapter a = adapter();
        if (a == null) { Toast.makeText(this, "Bluetooth nahi hai", Toast.LENGTH_SHORT).show(); return; }
        if (!a.isEnabled()) { startActivity(new Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)); return; }
        List<BluetoothDevice> list;
        try { list = new ArrayList<>(a.getBondedDevices()); } catch (SecurityException e) {
            Toast.makeText(this, "Bluetooth permission chahiye", Toast.LENGTH_SHORT).show();
            return;
        }
        if (list.isEmpty()) {
            new AlertDialog.Builder(this).setTitle("Koi paired device nahi")
                    .setMessage("Pehle phone ki Bluetooth settings mein controller phone ke saath pair karo.")
                    .setPositiveButton("Bluetooth settings", (d, w) -> startActivity(new Intent(Settings.ACTION_BLUETOOTH_SETTINGS)))
                    .setNegativeButton("Close", null).show();
            return;
        }
        String[] names = new String[list.size()];
        for (int i = 0; i < names.length; i++) names[i] = "📱 " + Gamepad.name(list.get(i));
        new AlertDialog.Builder(this).setTitle("Controller phone kaunsa hai?")
                .setItems(names, (d, w) -> {
                    ReceiverService.prefs(this).edit().putString("ctrl", list.get(w).getAddress()).apply();
                    ReceiverService.reconnect();
                    refresh();
                }).show();
    }

    @Override public void onReceiverStatus(String s, boolean connected) {
        status.setText((connected ? "🟢 " : "🔴 ") + s);
    }

    @Override public void onInput(String text) { live.setText(text); }
}
