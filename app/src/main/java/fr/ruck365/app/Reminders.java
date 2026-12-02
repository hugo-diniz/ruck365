package fr.ruck365.app;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Calendar;
import java.util.Locale;

/**
 * Toutes les notifications de l'app passent par ici.
 *
 * Le JavaScript envoie un « plan » (liste JSON) : pour chaque notification son id, son heure,
 * ses jours, son canal, son texte, la condition qui la fait sauter (« active » : déjà une séance
 * aujourd'hui, « am » / « pm » : créneau de pompes fait, « prog » : séance du programme faite,
 * « week » : objectif de la semaine atteint) et la vue à ouvrir au toucher.
 * Il envoie aussi l'état du jour à chaque enregistrement, pour que le récepteur décide sans
 * lancer l'interface.
 *
 * Chaque entrée est une alarme à fenêtre de 10 minutes, reprogrammée à chaque déclenchement :
 * ponctuelle, sans permission d'alarme exacte.
 */
final class Reminders {
    static final String PREFS = "ruck365";
    private static final int MAX = 12;

    private Reminders() { }

    /* ------------------------------------------------------------ canaux */

    static void channels(Context c) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;
        boolean fr = Locale.getDefault().getLanguage().equals("fr");
        String[][] chs = {
                {"rappels", fr ? "Rappel quotidien" : "Daily reminder"},
                {"routine", fr ? "Routine pompes" : "Push-up routine"},
                {"prog", fr ? "Programme d'entraînement" : "Training program"},
                {"week", fr ? "Objectif de la semaine" : "Weekly goal"},
                {"coros", fr ? "Activités COROS" : "COROS activities"},
                {"avent", fr ? "Défi de l'Avent" : "Advent challenge"},
        };
        for (String[] ch : chs) {
            nm.createNotificationChannel(new NotificationChannel(ch[0], ch[1], NotificationManager.IMPORTANCE_DEFAULT));
        }
    }

    /* ------------------------------------------------------------ plan */

    static JSONArray plan(Context c) {
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        try {
            return new JSONArray(p.getString("notif_plan", "[]"));
        } catch (Exception e) {
            return new JSONArray();
        }
    }

    static JSONObject entry(Context c, String id) {
        JSONArray a = plan(c);
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o != null && id.equals(o.optString("id"))) return o;
        }
        return null;
    }

    /** Remplace le plan et reprogramme toutes les alarmes. */
    static void setPlan(Context c, String json) {
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        JSONArray old = plan(c);
        for (int i = 0; i < old.length(); i++) {
            JSONObject o = old.optJSONObject(i);
            if (o != null) cancel(c, o.optInt("rc", -1));
        }
        p.edit().putString("notif_plan", json == null ? "[]" : json).apply();
        cancelLegacy(c);
        scheduleAll(c);
    }

    /** Alarmes des versions 1.0 à 1.4 (rappel unique, routine matin / soir). */
    private static void cancelLegacy(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        am.cancel(PendingIntent.getBroadcast(c, 0, new Intent(c, ReminderReceiver.class),
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        for (String sl : new String[]{"am", "pm"}) {
            Intent i = new Intent(c, ReminderReceiver.class);
            i.setAction("fr.ruck365.app.ROUTINE_" + sl);
            am.cancel(PendingIntent.getBroadcast(c, "am".equals(sl) ? 10 : 11, i,
                    PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        }
    }

    static void scheduleAll(Context c) {
        channels(c);
        JSONArray a = plan(c);
        for (int i = 0; i < a.length() && i < MAX; i++) {
            JSONObject o = a.optJSONObject(i);
            if (o != null) arm(c, o);
        }
    }

    private static PendingIntent pi(Context c, int rc, String id) {
        Intent i = new Intent(c, ReminderReceiver.class);
        i.setAction("fr.ruck365.app.NOTIF_" + rc);
        if (id != null) i.putExtra("id", id);
        return PendingIntent.getBroadcast(c, 100 + rc, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    private static void cancel(Context c, int rc) {
        if (rc < 0) return;
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am != null) am.cancel(pi(c, rc, null));
    }

    /** Prochaine occurrence d'une entrée (jour autorisé, heure future). */
    static void arm(Context c, JSONObject o) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        int rc = o.optInt("rc", -1);
        if (rc < 0) return;
        PendingIntent p = pi(c, rc, o.optString("id"));
        am.cancel(p);
        int days = o.optInt("days", 127);  // bit 0 = dimanche … bit 6 = samedi
        if (days == 0) return;
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.HOUR_OF_DAY, o.optInt("h", 18));
        cal.set(Calendar.MINUTE, o.optInt("m", 0));
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        long now = System.currentTimeMillis() + 30000;
        for (int k = 0; k < 8; k++) {
            int dow = cal.get(Calendar.DAY_OF_WEEK) - 1;
            if (cal.getTimeInMillis() > now && (days & (1 << dow)) != 0) break;
            cal.add(Calendar.DAY_OF_YEAR, 1);
        }
        am.setWindow(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), 10 * 60 * 1000L, p);
    }

    /* ------------------------------------------------------------ état du jour */

    static String today() {
        Calendar n = Calendar.getInstance();
        return String.format(Locale.ROOT, "%04d-%02d-%02d",
                n.get(Calendar.YEAR), n.get(Calendar.MONTH) + 1, n.get(Calendar.DAY_OF_MONTH));
    }

    /** Vrai si la condition « skip » est remplie aujourd'hui (pas de notification). */
    static boolean skip(Context c, String cond) {
        if (cond == null || cond.isEmpty()) return false;
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        try {
            JSONObject s = new JSONObject(p.getString("notif_state", "{}"));
            if ("week".equals(cond)) {
                // valable toute la semaine ISO enregistrée
                Calendar n = Calendar.getInstance();
                n.setFirstDayOfWeek(Calendar.MONDAY);
                n.setMinimalDaysInFirstWeek(4);
                String wk = String.format(Locale.ROOT, "%04d-W%02d", n.getWeekYear(), n.get(Calendar.WEEK_OF_YEAR));
                return wk.equals(s.optString("week")) && s.optBoolean("weekOk", false);
            }
            if (!today().equals(s.optString("date"))) return false;
            return s.optBoolean(cond, false);
        } catch (Exception e) {
            return false;
        }
    }

    /* ------------------------------------------------------------ affichage */

    static void show(Context c, int nid, String channel, String title, String body, String go) {
        if (Build.VERSION.SDK_INT >= 33
                && c.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)
                != android.content.pm.PackageManager.PERMISSION_GRANTED) return;
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;
        channels(c);
        Intent open = new Intent(c, MainActivity.class);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        if (go != null && !go.isEmpty()) open.putExtra("go", go);
        PendingIntent tap = PendingIntent.getActivity(c, 200 + nid, open,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        Notification.Builder b = new Notification.Builder(c, channel)
                .setSmallIcon(R.drawable.ic_mono)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(new Notification.BigTextStyle().bigText(body))
                .setContentIntent(tap)
                .setAutoCancel(true);
        nm.notify(nid, b.build());
    }
}
