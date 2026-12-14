// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.LruCache;
import android.widget.ImageView;

import java.text.Collator;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** The installed apps, and their icons drawn as rounded squares, loaded off the main thread. */
final class Apps {
    static final class App {
        final ComponentName component;
        final String label;
        final ActivityInfo info;

        App(ComponentName component, String label, ActivityInfo info) {
            this.component = component;
            this.label = label;
            this.info = info;
        }

        String key() { return component.flattenToShortString(); }
    }

    private final Context context;
    private final PackageManager pm;
    private final ExecutorService worker = Executors.newFixedThreadPool(2);
    private final Handler main = new Handler(Looper.getMainLooper());
    private final LruCache<String, Bitmap> icons;
    private int iconPx;

    Apps(Context c) {
        context = c.getApplicationContext();
        pm = context.getPackageManager();
        int kb = (int) (Runtime.getRuntime().maxMemory() / 1024 / 8);
        icons = new LruCache<String, Bitmap>(kb) {
            @Override protected int sizeOf(String k, Bitmap b) { return b.getByteCount() / 1024; }
        };
    }

    /** Every launchable app but this one's settings entry, by name. */
    List<App> load() {
        Intent main = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        List<ResolveInfo> found = pm.queryIntentActivities(main, 0);
        List<App> out = new ArrayList<>(found.size());
        for (ResolveInfo r : found) {
            ActivityInfo a = r.activityInfo;
            ComponentName cn = new ComponentName(a.packageName, a.name);
            CharSequence label = r.loadLabel(pm);
            out.add(new App(cn, label == null ? a.packageName : label.toString(), a));
        }
        Collator collator = Collator.getInstance();
        Collections.sort(out, (x, y) -> collator.compare(x.label, y.label));
        return out;
    }

    /** A first dock: the phone's browser, messages, camera, gallery, music and settings where found. */
    List<String> defaultDock(List<App> apps) {
        List<String> packages = new ArrayList<>();
        Intent[] wanted = {
                new Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")),
                new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MESSAGING),
                new Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA),
                new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_GALLERY),
                new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_EMAIL),
                new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MUSIC),
                new Intent(android.provider.Settings.ACTION_SETTINGS),
        };
        for (Intent i : wanted) {
            try {
                ResolveInfo r = pm.resolveActivity(i, PackageManager.MATCH_DEFAULT_ONLY);
                if (r != null && r.activityInfo != null && !"android".equals(r.activityInfo.packageName)
                        && !packages.contains(r.activityInfo.packageName))
                    packages.add(r.activityInfo.packageName);
            } catch (RuntimeException ignored) { }
        }
        List<String> keys = new ArrayList<>();
        for (String pkg : packages)
            for (App a : apps)
                if (a.component.getPackageName().equals(pkg)) { keys.add(a.key()); break; }
        return keys;
    }

    void setIconSize(int px) {
        if (px != iconPx) {
            iconPx = px;
            icons.evictAll();
        }
    }

    /** Puts the app's icon into `view`, from the cache or once drawn in the background. */
    void bind(App app, ImageView view) {
        final String key = app.key();
        view.setTag(key);
        Bitmap b = icons.get(key);
        if (b != null) {
            view.setImageBitmap(b);
            return;
        }
        view.setImageDrawable(null);
        final int size = iconPx;
        worker.execute(() -> {
            Bitmap drawn;
            try {
                drawn = draw(app.info.loadIcon(pm), size);
            } catch (RuntimeException e) {
                drawn = draw(pm.getDefaultActivityIcon(), size);
            }
            final Bitmap done = drawn;
            if (size == iconPx) icons.put(key, done);
            main.post(() -> { if (key.equals(view.getTag())) view.setImageBitmap(done); });
        });
    }

    /**
     * The icon as a rounded square: an adaptive icon's layers filled to the edge, a legacy
     * icon centred on white.
     */
    static Bitmap draw(Drawable icon, int size) {
        Bitmap out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(out);
        Path clip = new Path();
        float r = size * 0.225f;
        clip.addRoundRect(new RectF(0, 0, size, size), r, r, Path.Direction.CW);
        c.save();
        c.clipPath(clip);
        if (icon instanceof AdaptiveIconDrawable) {
            AdaptiveIconDrawable a = (AdaptiveIconDrawable) icon;
            // The layers are 108 units with the safe 72 in the middle: draw them 1.5x so the
            // middle two thirds fill the square.
            int pad = size / 4;
            Drawable bg = a.getBackground(), fg = a.getForeground();
            if (bg != null) { bg.setBounds(-pad, -pad, size + pad, size + pad); bg.draw(c); }
            else c.drawColor(0xFFFFFFFF);
            if (fg != null) { fg.setBounds(-pad, -pad, size + pad, size + pad); fg.draw(c); }
        } else {
            c.drawColor(0xFFFFFFFF);
            int inset = Math.round(size * 0.14f);
            icon.setBounds(inset, inset, size - inset, size - inset);
            icon.draw(c);
        }
        c.restore();
        // A hairline edge so white icons stay visible on light wallpapers.
        Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
        edge.setStyle(Paint.Style.STROKE);
        edge.setStrokeWidth(Math.max(1f, size / 96f));
        edge.setColor(0x1F000000);
        c.drawPath(clip, edge);
        return out;
    }
}
