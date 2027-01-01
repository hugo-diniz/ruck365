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
    private static final int MAX = 90;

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
        // séances du plan : notification qui s'affiche en haut de l'écran
        NotificationChannel pl = new NotificationChannel("plan", fr ? "Séances du plan" : "Plan sessions", NotificationManager.IMPORTANCE_HIGH);
        pl.setDescription(fr ? "Séance du jour, rattrapage, bilan, semaine à venir" : "Today's session, catch-up, check, next week");
        nm.createNotificationChannel(pl);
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
        long at = o.optLong("at", 0);
        if (at > 0) {
            // notification datée (séance du plan…) : une seule fois, si elle est encore à venir
            if (at > System.currentTimeMillis() + 5000) set(c, am, at, p);
            return;
        }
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
        set(c, am, cal.getTimeInMillis(), p);
    }

    /**
     * Programme l'alarme pour qu'elle sonne même téléphone en veille (Doze) : à la minute près si
     * Android autorise les alarmes exactes pour l'app, sinon à quelques minutes près.
     */
    private static void set(Context c, AlarmManager am, long t, PendingIntent p) {
        try {
            if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, p);
                return;
            }
        } catch (SecurityException ignored) { }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, p);
    }

    /** Rappel de test dans une minute, par le même chemin que les vrais (alarme → récepteur → notification). */
    static void testSoon(Context c, String title, String body) {
        try {
            JSONArray a = plan(c);
            JSONArray b = new JSONArray();
            for (int i = 0; i < a.length(); i++) {
                JSONObject o = a.optJSONObject(i);
                if (o != null && !"test".equals(o.optString("id"))) b.put(o);
            }
            JSONObject t = new JSONObject();
            t.put("id", "test");
            t.put("rc", 19);
            t.put("at", System.currentTimeMillis() + 60_000);
            t.put("ch", "plan");
            t.put("title", title);
            t.put("body", body);
            b.put(t);
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("notif_plan", b.toString()).apply();
            arm(c, t);
        } catch (Exception e) {
            RuckApp.log(c, "rappel test : " + e);
        }
    }

    /** État des notifications, pour l'écran « Ça ne marche pas ? ». */
    static String diag(Context c) {
        try {
            JSONObject o = new JSONObject();
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            boolean perm = Build.VERSION.SDK_INT < 33
                    || c.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == android.content.pm.PackageManager.PERMISSION_GRANTED;
            o.put("perm", perm);
            o.put("enabled", nm == null || nm.areNotificationsEnabled());
            JSONArray off = new JSONArray();
            if (nm != null && Build.VERSION.SDK_INT >= 26) {
                channels(c);
                for (NotificationChannel ch : nm.getNotificationChannels())
                    if (ch.getImportance() == NotificationManager.IMPORTANCE_NONE) off.put(ch.getId());
            }
            o.put("blocked", off);
            AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
            o.put("exact", Build.VERSION.SDK_INT < 31 || (am != null && am.canScheduleExactAlarms()));
            android.os.PowerManager pm = (android.os.PowerManager) c.getSystemService(Context.POWER_SERVICE);
            o.put("battery", pm == null || pm.isIgnoringBatteryOptimizations(c.getPackageName()));
            JSONArray a = plan(c);
            o.put("n", a.length());
            long next = Long.MAX_VALUE;
            String nextT = "";
            long now = System.currentTimeMillis();
            for (int i = 0; i < a.length(); i++) {
                JSONObject e = a.optJSONObject(i);
                if (e == null) continue;
                long t = e.optLong("at", 0);
                if (t > now && t < next) {
                    next = t;
                    nextT = e.optString("title");
                }
            }
            if (next != Long.MAX_VALUE) {
                o.put("next", next);
                o.put("nextTitle", nextT);
            }
            return o.toString();
        } catch (Exception e) {
            return "{}";
        }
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
            if (cond.startsWith("plan:")) {
                // séance du plan déjà faite (ou sautée, reportée)
                JSONArray d = s.optJSONArray("planDone");
                if (d == null) return false;
                for (int i = 0; i < d.length(); i++) if (cond.substring(5).equals(d.optString(i))) return true;
                return false;
            }
            if (!today().equals(s.optString("date"))) return false;
            return s.optBoolean(cond, false);
        } catch (Exception e) {
            return false;
        }
    }

    /* ------------------------------------------------------------ affichage */

    static void show(Context c, int nid, String channel, String title, String body, String go) {
        show(c, nid, channel, title, body, go, null);
    }

    static void show(Context c, int nid, String channel, String title, String body, String go, JSONArray actions) {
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
        if ("plan".equals(channel)) b.setCategory(Notification.CATEGORY_REMINDER);
        // boutons : Commencer, Version courte, Demain… (ouvrent l'app sur la bonne action)
        if (actions != null) {
            for (int k = 0; k < actions.length() && k < 3; k++) {
                JSONObject a = actions.optJSONObject(k);
                if (a == null) continue;
                Intent ai = new Intent(c, MainActivity.class);
                ai.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
                ai.putExtra("go", a.optString("go"));
                ai.setAction("fr.ruck365.app.ACT_" + nid + "_" + k);
                PendingIntent ap = PendingIntent.getActivity(c, 5000 + nid * 4 + k, ai,
                        PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
                b.addAction(new Notification.Action.Builder(null, a.optString("l"), ap).build());
            }
        }
        nm.notify(nid, b.build());
    }
}
