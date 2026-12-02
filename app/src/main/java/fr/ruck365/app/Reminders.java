package fr.ruck365.app;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

import java.util.Calendar;

/**
 * Programme (ou annule) le rappel quotidien et les deux rappels de la routine pompes
 * (matin et soir). Les rappels de routine sont des alarmes à fenêtre de 10 minutes,
 * reprogrammées à chaque déclenchement : plus ponctuelles qu'une alarme répétée inexacte,
 * sans demander la permission d'alarme exacte.
 */
final class Reminders {
    static final String PREFS = "ruck365";

    private Reminders() { }

    static void schedule(Context c) {
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        PendingIntent pi = PendingIntent.getBroadcast(c, 0, new Intent(c, ReminderReceiver.class),
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        am.cancel(pi);
        if (!p.getBoolean("rem_on", false)) return;
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.HOUR_OF_DAY, p.getInt("rem_h", 18));
        cal.set(Calendar.MINUTE, p.getInt("rem_m", 30));
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        if (cal.getTimeInMillis() <= System.currentTimeMillis()) cal.add(Calendar.DAY_OF_YEAR, 1);
        // inexact : pas besoin de permission d'alarme exacte, Android regroupe pour la batterie
        am.setInexactRepeating(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), AlarmManager.INTERVAL_DAY, pi);
    }

    static void scheduleAll(Context c) {
        schedule(c);
        slot(c, "am");
        slot(c, "pm");
    }

    static PendingIntent slotIntent(Context c, String slot) {
        Intent i = new Intent(c, ReminderReceiver.class);
        i.setAction("fr.ruck365.app.ROUTINE_" + slot);
        i.putExtra("slot", slot);
        return PendingIntent.getBroadcast(c, "am".equals(slot) ? 10 : 11, i,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    /** Prochain rappel de routine pour « am » ou « pm ». */
    static void slot(Context c, String slot) {
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        PendingIntent pi = slotIntent(c, slot);
        am.cancel(pi);
        if (!p.getBoolean("rt_on", false) || !p.getBoolean("rt_rem", true)) return;
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.HOUR_OF_DAY, p.getInt("rt_" + slot + "_h", "am".equals(slot) ? 7 : 21));
        cal.set(Calendar.MINUTE, p.getInt("rt_" + slot + "_m", "am".equals(slot) ? 30 : 0));
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        if (cal.getTimeInMillis() <= System.currentTimeMillis() + 30000) cal.add(Calendar.DAY_OF_YEAR, 1);
        am.setWindow(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), 10 * 60 * 1000L, pi);
    }
}
