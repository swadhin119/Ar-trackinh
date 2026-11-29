package com.videowall.live;

import android.content.SharedPreferences;
import android.media.MediaPlayer;
import android.service.wallpaper.WallpaperService;
import android.view.SurfaceHolder;

import java.io.File;

public class VideoWallpaperService extends WallpaperService {

    @Override
    public Engine onCreateEngine() {
        return new VideoEngine();
    }

    private class VideoEngine extends Engine implements SharedPreferences.OnSharedPreferenceChangeListener {
        private MediaPlayer player;
        private SurfaceHolder holder;
        private boolean visible;
        private boolean prepared;

        @Override
        public void onCreate(SurfaceHolder surfaceHolder) {
            super.onCreate(surfaceHolder);
            setTouchEventsEnabled(false);
            VideoStore.prefs(VideoWallpaperService.this).registerOnSharedPreferenceChangeListener(this);
        }

        @Override
        public void onSurfaceCreated(SurfaceHolder h) {
            super.onSurfaceCreated(h);
            holder = h;
            startPlayer();
        }

        @Override
        public void onSurfaceDestroyed(SurfaceHolder h) {
            super.onSurfaceDestroyed(h);
            releasePlayer();
            holder = null;
        }

        @Override
        public void onVisibilityChanged(boolean v) {
            visible = v;
            if (player == null || !prepared) return;
            // screen band ya app khuli ho to video ruk jata hai, battery bachti hai
            if (v) player.start(); else player.pause();
        }

        @Override
        public void onDestroy() {
            VideoStore.prefs(VideoWallpaperService.this).unregisterOnSharedPreferenceChangeListener(this);
            releasePlayer();
            super.onDestroy();
        }

        @Override
        public void onSharedPreferenceChanged(SharedPreferences p, String key) {
            if (VideoStore.KEY_VERSION.equals(key)) {
                startPlayer();
            } else if (VideoStore.KEY_SOUND.equals(key) && player != null) {
                float vol = p.getBoolean(VideoStore.KEY_SOUND, false) ? 1f : 0f;
                player.setVolume(vol, vol);
            }
        }

        private void startPlayer() {
            releasePlayer();
            File f = VideoStore.videoFile(VideoWallpaperService.this);
            if (holder == null || !f.exists()) return;
            try {
                MediaPlayer mp = new MediaPlayer();
                mp.setSurface(holder.getSurface());
                mp.setDataSource(f.getAbsolutePath());
                mp.setLooping(true);
                float vol = VideoStore.prefs(VideoWallpaperService.this)
                        .getBoolean(VideoStore.KEY_SOUND, false) ? 1f : 0f;
                mp.setVolume(vol, vol);
                mp.setOnPreparedListener(m -> {
                    prepared = true;
                    // poori screen bharo, video stretch na ho (side se thoda crop hoga)
                    m.setVideoScalingMode(MediaPlayer.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING);
                    if (visible || isPreview()) m.start();
                });
                mp.setOnErrorListener((m, what, extra) -> {
                    releasePlayer();
                    return true;
                });
                mp.prepareAsync();
                player = mp;
            } catch (Exception e) {
                releasePlayer();
            }
        }

        private void releasePlayer() {
            prepared = false;
            if (player != null) {
                try { player.reset(); } catch (Exception ignored) {}
                player.release();
                player = null;
            }
        }
    }
}
