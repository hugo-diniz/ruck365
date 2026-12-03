package fr.ruck365.app;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.widget.RemoteViews;

import org.json.JSONObject;

import java.util.Locale;

/**
 * Widget : semaine en cours, routine pompes (touche « Matin » ou « Soir » pour valider)
 * et prochaine séance du programme. Les validations faites ici sont rangées dans
 * « widget_actions » et appliquées par l'app à sa prochaine ouverture.
 */
public class RuckWidget extends AppWidgetProvider {
    static final String ACT = "fr.ruck365.app.WIDGET_DONE";

    static void updateAll(Context c) {
        AppWidgetManager m = AppWidgetManager.getInstance(c);
        int[] ids = m.getAppWidgetIds(new ComponentName(c, RuckWidget.class));
        for (int id : ids) m.updateAppWidget(id, views(c));
    }

    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        for (int id : ids) m.updateAppWidget(id, views(c));
    }

    @Override
    public void onReceive(Context c, Intent i) {
        super.onReceive(c, i);
        if (!ACT.equals(i.getAction())) return;
        String slot = i.getStringExtra("slot");
        if (slot == null) return;
        SharedPreferences p = c.getSharedPreferences(Reminders.PREFS, Context.MODE_PRIVATE);
        String today = Reminders.today();
        try {
            JSONObject w = new JSONObject(p.getString("widget", "{}"));
            if (!today.equals(w.optString("date")) || w.optBoolean(slot, false)) {
                openApp(c);  // état d'un autre jour ou déjà fait : on ouvre l'app
                return;
            }
            w.put(slot, true);
            p.edit().putString("widget", w.toString())
                    .putString("widget_actions", p.getString("widget_actions", "") + slot + "@" + today + ";")
                    .apply();
            // plus de rappel pour ce créneau aujourd'hui
            JSONObject s = new JSONObject(p.getString("notif_state", "{}"));
            if (today.equals(s.optString("date"))) {
                s.put(slot, true);
                p.edit().putString("notif_state", s.toString()).apply();
            }
        } catch (Exception ignored) { }
        updateAll(c);
    }

    private static void openApp(Context c) {
        Intent o = new Intent(c, MainActivity.class);
        o.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        c.startActivity(o);
    }

    private static RemoteViews views(Context c) {
        SharedPreferences p = c.getSharedPreferences(Reminders.PREFS, Context.MODE_PRIVATE);
        boolean fr = Locale.getDefault().getLanguage().equals("fr");
        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget_ruck);
        JSONObject w;
        try {
            w = new JSONObject(p.getString("widget", "{}"));
        } catch (Exception e) {
            w = new JSONObject();
        }
        boolean today = Reminders.today().equals(w.optString("date"));
        boolean am = today && w.optBoolean("am", false), pm = today && w.optBoolean("pm", false);
        int n = w.optInt("n", 25);
        v.setTextViewText(R.id.w_week, w.optString("week", ""));
        v.setTextViewText(R.id.w_am_t, (am ? "✓ " : "") + (fr ? "Matin" : "Morning"));
        v.setTextViewText(R.id.w_am_s, am ? (fr ? "fait" : "done") : n + (fr ? " pompes" : " push-ups"));
        v.setTextViewText(R.id.w_pm_t, (pm ? "✓ " : "") + (fr ? "Soir" : "Evening"));
        v.setTextViewText(R.id.w_pm_s, pm ? (fr ? "fait" : "done") : n + (fr ? " pompes" : " push-ups"));
        v.setInt(R.id.w_am, "setBackgroundResource", am ? R.drawable.w_btn_done : R.drawable.w_btn);
        v.setInt(R.id.w_pm, "setBackgroundResource", pm ? R.drawable.w_btn_done : R.drawable.w_btn);
        // couleur d'accent choisie dans l'app
        try {
            int acc = android.graphics.Color.parseColor(w.optString("accent", "#FF5A5F"));
            v.setTextColor(R.id.w_am_s, acc);
            v.setTextColor(R.id.w_pm_s, acc);
            v.setInt(R.id.w_dot, "setColorFilter", acc);
        } catch (Exception ignored) { }
        String next = w.optString("next", "");
        v.setTextViewText(R.id.w_next, next.isEmpty() ? (fr ? "Touchez pour ouvrir Ruck 365" : "Tap to open Ruck 365") : next);

        Intent open = new Intent(c, MainActivity.class);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        v.setOnClickPendingIntent(R.id.w_root, PendingIntent.getActivity(c, 300, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        v.setOnClickPendingIntent(R.id.w_am, slot(c, "am", 301));
        v.setOnClickPendingIntent(R.id.w_pm, slot(c, "pm", 302));
        return v;
    }

    private static PendingIntent slot(Context c, String s, int rc) {
        Intent i = new Intent(c, RuckWidget.class);
        i.setAction(ACT);
        i.putExtra("slot", s);
        return PendingIntent.getBroadcast(c, rc, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
}
