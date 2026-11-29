package com.videowall.live;

import android.content.Context;
import android.content.SharedPreferences;

import java.io.File;

/** Chuna hua video app ki private storage mein rehta hai, taaki gallery se delete hone par bhi wallpaper chalta rahe. */
final class VideoStore {
    static final String PREFS = "wallpaper";
    static final String KEY_VERSION = "version";
    static final String KEY_SOUND = "sound";

    private VideoStore() {}

    static File videoFile(Context c) {
        return new File(c.getFilesDir(), "wallpaper_video");
    }

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static boolean hasVideo(Context c) {
        File f = videoFile(c);
        return f.exists() && f.length() > 0;
    }
}
