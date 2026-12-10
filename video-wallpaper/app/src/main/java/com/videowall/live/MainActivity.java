package com.videowall.live;

import android.app.Activity;
import android.app.WallpaperInfo;
import android.app.WallpaperManager;
import android.content.ComponentName;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.Button;
import android.widget.ProgressBar;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;
import android.widget.VideoView;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;

public class MainActivity extends Activity {
    private static final int REQ_PICK = 1;

    private VideoView preview;
    private TextView empty;
    private ProgressBar progress;
    private Button pick, apply;
    private final Handler main = new Handler(Looper.getMainLooper());

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        setContentView(R.layout.activity_main);
        preview = findViewById(R.id.preview);
        empty = findViewById(R.id.empty);
        progress = findViewById(R.id.progress);
        pick = findViewById(R.id.pick);
        apply = findViewById(R.id.apply);
        Switch sound = findViewById(R.id.sound);

        sound.setChecked(VideoStore.prefs(this).getBoolean(VideoStore.KEY_SOUND, false));
        sound.setOnCheckedChangeListener((b, on) ->
                VideoStore.prefs(this).edit().putBoolean(VideoStore.KEY_SOUND, on).apply());

        pick.setOnClickListener(v -> {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("video/*");
            startActivityForResult(i, REQ_PICK);
        });
        apply.setOnClickListener(v -> applyWallpaper(VideoWallpaperService.class));
        findViewById(R.id.countdown).setOnClickListener(v -> applyWallpaper(CountdownWallpaperService.class));
        findViewById(R.id.demo).setOnClickListener(v -> startActivity(new Intent(this, DemoActivity.class)));

        if (VideoStore.hasVideo(this)) showPreview();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (preview.getVisibility() == View.VISIBLE) preview.start();
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req == REQ_PICK && res == RESULT_OK && data != null && data.getData() != null) {
            copyVideo(data.getData());
        }
    }

    private void copyVideo(Uri uri) {
        progress.setVisibility(View.VISIBLE);
        pick.setEnabled(false);
        apply.setEnabled(false);
        preview.stopPlayback();
        preview.setVisibility(View.GONE);
        empty.setVisibility(View.GONE);

        new Thread(() -> {
            boolean ok = false;
            File dest = VideoStore.videoFile(this);
            File tmp = new File(getFilesDir(), "incoming.tmp");
            try (InputStream in = getContentResolver().openInputStream(uri);
                 OutputStream out = new FileOutputStream(tmp)) {
                byte[] buf = new byte[1 << 16];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                out.flush();
                ok = tmp.length() > 0 && tmp.renameTo(dest);
            } catch (Exception e) {
                ok = false;
            }
            if (!ok) tmp.delete();
            final boolean success = ok;
            main.post(() -> {
                progress.setVisibility(View.GONE);
                pick.setEnabled(true);
                if (success) {
                    // version badalne se chalta hua wallpaper naya video load kar leta hai
                    int ver = VideoStore.prefs(this).getInt(VideoStore.KEY_VERSION, 0) + 1;
                    VideoStore.prefs(this).edit().putInt(VideoStore.KEY_VERSION, ver).apply();
                    showPreview();
                    if (isOurWallpaperActive()) {
                        Toast.makeText(this, "Wallpaper update ho gaya ✅", Toast.LENGTH_SHORT).show();
                    }
                } else {
                    Toast.makeText(this, "Video load nahi hua, dusra try karo", Toast.LENGTH_LONG).show();
                    if (VideoStore.hasVideo(this)) showPreview(); else empty.setVisibility(View.VISIBLE);
                }
            });
        }).start();
    }

    private void showPreview() {
        empty.setVisibility(View.GONE);
        preview.setVisibility(View.VISIBLE);
        preview.setVideoURI(Uri.fromFile(VideoStore.videoFile(this)));
        preview.setOnPreparedListener(mp -> {
            mp.setLooping(true);
            mp.setVolume(0f, 0f);
            preview.start();
        });
        preview.setOnErrorListener((mp, what, extra) -> {
            Toast.makeText(this, "Ye video phone pe chal nahi raha", Toast.LENGTH_LONG).show();
            return true;
        });
        apply.setEnabled(true);
    }

    private boolean isOurWallpaperActive() {
        WallpaperInfo info = WallpaperManager.getInstance(this).getWallpaperInfo();
        return info != null && info.getPackageName().equals(getPackageName());
    }

    private void applyWallpaper(Class<?> service) {
        Intent i = new Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER);
        i.putExtra(WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT,
                new ComponentName(this, service));
        try {
            startActivity(i);
        } catch (Exception e) {
            // kuch phones pe direct screen nahi khulti, tab live wallpaper list kholo
            try {
                startActivity(new Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER));
                Toast.makeText(this, "List mein \"" + (service == VideoWallpaperService.class
                        ? "Video Wallpaper" : "Doomsday Countdown") + "\" chuno", Toast.LENGTH_LONG).show();
            } catch (Exception e2) {
                Toast.makeText(this, "Is phone pe live wallpaper support nahi hai", Toast.LENGTH_LONG).show();
            }
        }
    }

    @Override
    protected void onPause() {
        super.onPause();
        preview.pause();
    }
}
