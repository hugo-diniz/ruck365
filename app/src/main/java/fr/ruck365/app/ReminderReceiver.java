package fr.ruck365.app;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

import org.json.JSONObject;

/** Déclenchement d'une entrée du plan : reprogramme la suivante, puis notifie sauf si c'est déjà fait. */
public class ReminderReceiver extends BroadcastReceiver {

    @Override
    public void onReceive(Context c, Intent intent) {
        String id = intent == null ? null : intent.getStringExtra("id");
        if (id == null) return;
        JSONObject o = Reminders.entry(c, id);
        if (o == null) return;
        Reminders.arm(c, o);
        if (Reminders.skip(c, o.optString("skip"))) return;
        Reminders.show(c, 1 + o.optInt("rc", 0), o.optString("ch", "rappels"),
                o.optString("title", "Ruck 365"), o.optString("body", ""), o.optString("go", ""));
    }
}
