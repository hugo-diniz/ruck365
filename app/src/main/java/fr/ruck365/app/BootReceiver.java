package fr.ruck365.app;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Les alarmes sont effacées au redémarrage : on reprogramme les rappels. */
public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent intent) {
        String a = intent.getAction();
        if (Intent.ACTION_BOOT_COMPLETED.equals(a) || "android.intent.action.MY_PACKAGE_REPLACED".equals(a)) {
            RuckApp.safe(c, "notifications (démarrage)", () -> Reminders.scheduleAll(c));
            RuckApp.safe(c, "COROS (démarrage)", () -> CorosJob.schedule(c));
            RuckApp.safe(c, "widget (démarrage)", () -> RuckWidget.updateAll(c));
        }
    }
}
