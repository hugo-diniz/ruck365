package fr.ruck365.app;

import android.Manifest;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;

import java.util.Calendar;
import java.util.Locale;

/** Affiche le rappel, sauf si une séance est déjà enregistrée aujourd'hui. */
public class ReminderReceiver extends BroadcastReceiver {
    private static final String CHANNEL = "rappels";

    @Override
    public void onReceive(Context c, Intent intent) {
        SharedPreferences p = c.getSharedPreferences(Reminders.PREFS, Context.MODE_PRIVATE);
        if (!p.getBoolean("rem_on", false)) return;
        Calendar now = Calendar.getInstance();
        String today = String.format(Locale.ROOT, "%04d-%02d-%02d",
                now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1, now.get(Calendar.DAY_OF_MONTH));
        if (today.equals(p.getString("last_active", ""))) return;
        if (Build.VERSION.SDK_INT >= 33
                && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return;

        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;
        boolean fr = Locale.getDefault().getLanguage().equals("fr");
        nm.createNotificationChannel(new NotificationChannel(CHANNEL, fr ? "Rappels" : "Reminders",
                NotificationManager.IMPORTANCE_DEFAULT));

        Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        PendingIntent tap = open == null ? null
                : PendingIntent.getActivity(c, 1, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Notification.Builder b = new Notification.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_mono)
                .setContentTitle(p.getString("rem_title", "Ruck 365"))
                .setContentText(p.getString("rem_body", fr ? "Pas encore de séance aujourd'hui." : "No session yet today."))
                .setAutoCancel(true);
        if (tap != null) b.setContentIntent(tap);
        nm.notify(1, b.build());
    }
}
