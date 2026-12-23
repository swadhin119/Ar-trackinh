package com.heroar.camera;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.util.DisplayMetrics;
import android.util.TypedValue;
import android.widget.RemoteViews;

/**
 * Christmas tree clock. All motion (light fades, swinging ornaments, clock) lives in the
 * layout and is run by the launcher, so no service, alarm or periodic update is needed.
 */
public class XmasTreeWidget extends AppWidgetProvider {

    /** Width / height of the artwork stage. */
    private static final float STAGE = 900f / 1200f;

    @Override
    public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        for (int id : ids) {
            manager.updateAppWidget(id, build(context, manager.getAppWidgetOptions(id)));
        }
    }

    @Override
    public void onAppWidgetOptionsChanged(Context context, AppWidgetManager manager, int id, Bundle options) {
        manager.updateAppWidget(id, build(context, options));
    }

    static RemoteViews build(Context context, Bundle o) {
        // Launchers report portrait as min width x max height, landscape as max width x min height.
        RemoteViews portrait = sized(context,
                o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH),
                o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT));
        RemoteViews landscape = sized(context,
                o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH),
                o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT));
        return new RemoteViews(landscape, portrait);
    }

    /** Pads the root so the content area is exactly 3:4, and scales the text with it. */
    private static RemoteViews sized(Context context, int widthDp, int heightDp) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.widget_xmas);
        if (widthDp > 0 && heightDp > 0) {
            DisplayMetrics dm = context.getResources().getDisplayMetrics();
            float w = widthDp * dm.density, h = heightDp * dm.density;
            int padX = Math.round(Math.max(0, w - h * STAGE) / 2);
            int padY = Math.round(Math.max(0, h - w / STAGE) / 2);
            views.setViewPadding(R.id.xmas_root, padX, padY, padX, padY);
            float unit = (w - 2 * padX) / 900f;
            views.setTextViewTextSize(R.id.xmas_time, TypedValue.COMPLEX_UNIT_PX, 138 * unit);
            views.setTextViewTextSize(R.id.xmas_day, TypedValue.COMPLEX_UNIT_PX, 42 * unit);
            views.setTextViewTextSize(R.id.xmas_date, TypedValue.COMPLEX_UNIT_PX, 42 * unit);
        }
        Intent open = new Intent(context, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        views.setOnClickPendingIntent(R.id.xmas_root, PendingIntent.getActivity(
                context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        return views;
    }
}
