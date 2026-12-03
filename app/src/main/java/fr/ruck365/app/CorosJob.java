package fr.ruck365.app;

import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.ComponentName;
import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Calendar;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Synchro COROS en arrière-plan (toutes les 4 h environ, avec réseau) : interroge le serveur MCP,
 * garde les réponses brutes pour que l'app les convertisse en séances à la prochaine ouverture,
 * et notifie s'il y a des activités que l'app ne connaît pas encore.
 * La conversion reste dans l'app (une seule logique) ; ici on ne fait que compter les labelId.
 */
public class CorosJob extends JobService {
    private static final int JOB_ID = 365;
    private static final Pattern LABEL = Pattern.compile("label_?[Ii][Dd]\\\\?\"?\\s*[:=]?\\s*\\\\?\"?((?=[A-Za-z_-]*\\d)[A-Za-z0-9_-]{4,})", Pattern.CASE_INSENSITIVE);

    static void schedule(Context c) {
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (js == null) return;
        SharedPreferences p = c.getSharedPreferences(Reminders.PREFS, Context.MODE_PRIVATE);
        boolean on = p.getBoolean("coros_bg", true) && Coros.get(c).core().connected();
        if (!on) {
            js.cancel(JOB_ID);
            return;
        }
        for (JobInfo j : js.getAllPendingJobs()) if (j.getId() == JOB_ID) return;
        JobInfo.Builder b = new JobInfo.Builder(JOB_ID, new ComponentName(c, CorosJob.class))
                .setPeriodic(4 * 60 * 60 * 1000L, 60 * 60 * 1000L)
                .setPersisted(true);
        try {
            js.schedule(b.setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).build());
        } catch (SecurityException e) {
            // sans la permission d'état réseau : on planifie sans contrainte, la synchro gère l'absence de réseau
            js.schedule(b.setRequiredNetworkType(JobInfo.NETWORK_TYPE_NONE).build());
        }
    }

    /** Réponses en attente (tableau JSON de textes), effacées à la lecture. */
    static String take(Context c) {
        SharedPreferences p = c.getSharedPreferences(Reminders.PREFS, Context.MODE_PRIVATE);
        String v = p.getString("coros_pending", "");
        p.edit().remove("coros_pending").apply();
        return v;
    }

    @Override
    public boolean onStartJob(final JobParameters params) {
        new Thread(() -> {
            try {
                run();
            } catch (Exception ignored) {
            } finally {
                jobFinished(params, false);
            }
        }, "coros-job").start();
        return true;
    }

    @Override
    public boolean onStopJob(JobParameters params) {
        return true;
    }

    private void run() throws Exception {
        CorosCore core = Coros.get(this).core();
        if (!core.connected()) return;
        Calendar end = Calendar.getInstance();
        Calendar start = (Calendar) end.clone();
        start.add(Calendar.DAY_OF_YEAR, -3);
        JSONObject a = new JSONObject();
        a.put("startDate", ymd(start));
        a.put("endDate", ymd(end));
        a.put("sportTypeCodes", new JSONArray().put(65535));
        a.put("minDistanceKm", 0);
        a.put("maxDistanceKm", 0);
        a.put("minDurationMinutes", 0);
        a.put("maxDurationMinutes", 0);
        a.put("maxAveragePace", "");
        a.put("locationKeyword", "");
        a.put("limit", 50);
        String res = core.callTool("querySportRecords", a);

        SharedPreferences p = getSharedPreferences(Reminders.PREFS, MODE_PRIVATE);
        Set<String> known = new HashSet<>();
        for (String s : p.getString("coros_known", "").split(",")) if (!s.isEmpty()) known.add(s);
        Set<String> found = new HashSet<>();
        Matcher m = LABEL.matcher(res);
        while (m.find()) found.add(m.group(1));
        found.removeAll(known);

        JSONArray pend;
        try {
            pend = new JSONArray(p.getString("coros_pending", "[]"));
        } catch (Exception e) {
            pend = new JSONArray();
        }
        if (pend.length() < 20) pend.put(res);
        StringBuilder k = new StringBuilder(p.getString("coros_known", ""));
        for (String f : found) k.append(k.length() > 0 ? "," : "").append(f);
        p.edit().putString("coros_pending", pend.toString()).putString("coros_known", k.toString()).apply();

        if (!found.isEmpty() && p.getBoolean("coros_notif", true)) {
            boolean fr = Locale.getDefault().getLanguage().equals("fr");
            int n = found.size();
            Reminders.show(this, 7, "coros",
                    fr ? (n > 1 ? n + " nouvelles activités COROS" : "Nouvelle activité COROS")
                       : (n > 1 ? n + " new COROS activities" : "New COROS activity"),
                    fr ? "Ouvre Ruck 365 pour les ajouter à ton score." : "Open Ruck 365 to add them to your score.",
                    "log");
        }
    }

    private static String ymd(Calendar c) {
        return String.format(Locale.ROOT, "%04d%02d%02d", c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH));
    }
}
