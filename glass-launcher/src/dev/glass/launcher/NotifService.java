// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.app.Notification;
import android.content.ComponentName;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import java.util.ArrayList;
import java.util.List;

/**
 * Hands the phone's notifications to the Control Center, once the user allows Notification
 * access. Nothing is stored or sent anywhere: the list lives in memory while the service runs.
 */
public final class NotifService extends NotificationListenerService {
    interface Listener { void onNotificationsChanged(); }

    private static NotifService live;
    private static Listener listener;
    private static final Handler main = new Handler(Looper.getMainLooper());

    static void setListener(Listener l) { listener = l; }

    static boolean allowed(Context c) {
        String flat = Settings.Secure.getString(c.getContentResolver(), "enabled_notification_listeners");
        ComponentName me = new ComponentName(c, NotifService.class);
        return flat != null && (flat.contains(me.flattenToString()) || flat.contains(me.flattenToShortString()));
    }

    /** What the panel shows: clearable notifications that have a title or text, newest first. */
    static List<StatusBarNotification> current() {
        List<StatusBarNotification> out = new ArrayList<>();
        NotifService s = live;
        if (s == null) return out;
        try {
            StatusBarNotification[] all = s.getActiveNotifications();
            if (all == null) return out;
            for (StatusBarNotification n : all) {
                Notification x = n.getNotification();
                if ((x.flags & Notification.FLAG_GROUP_SUMMARY) != 0) continue;
                CharSequence title = x.extras.getCharSequence(Notification.EXTRA_TITLE);
                CharSequence text = x.extras.getCharSequence(Notification.EXTRA_TEXT);
                if (title == null && text == null) continue;
                out.add(n);
            }
        } catch (RuntimeException ignored) {
            // the listener is being rebound
        }
        out.sort((a, b) -> Long.compare(b.getPostTime(), a.getPostTime()));
        return out;
    }

    static void dismiss(StatusBarNotification n) {
        NotifService s = live;
        if (s != null) {
            try { s.cancelNotification(n.getKey()); } catch (RuntimeException ignored) { }
        }
    }

    static void dismissAll() {
        NotifService s = live;
        if (s != null) {
            try { s.cancelAllNotifications(); } catch (RuntimeException ignored) { }
        }
    }

    private static void changed() {
        main.post(() -> { if (listener != null) listener.onNotificationsChanged(); });
    }

    @Override public void onListenerConnected() { live = this; changed(); }
    @Override public void onListenerDisconnected() { if (live == this) live = null; changed(); }
    @Override public void onNotificationPosted(StatusBarNotification sbn) { changed(); }
    @Override public void onNotificationRemoved(StatusBarNotification sbn) { changed(); }
}
