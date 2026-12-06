package fr.ruck365.app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Build;
import android.os.Bundle;
import android.os.IBinder;
import android.os.Looper;

import androidx.annotation.NonNull;

import java.io.File;
import java.io.FileWriter;
import java.util.Locale;

/**
 * Suivi GPS au premier plan : continue écran verrouillé, téléphone en poche.
 * Chaque position précise est ajoutée à files/rec.csv (temps ms, lat, lon, précision, altitude, vitesse),
 * ce qui permet de reprendre une sortie même si l'app a été fermée.
 */
public class TrackService extends Service {
    interface Sink { void onLoc(Location l); }

    static volatile Sink sink;
    static volatile boolean running, paused;
    static volatile String title = "";
    static volatile long startedAt, pausedAt, pausedTotal;
    static volatile boolean voice;
    static volatile String lang = "fr", kind = "";

    private static final String CH = "suivi";
    private static final int NID = 365;

    private LocationManager lm;
    private Location last;
    private double dist;
    private long lastNotif;
    private int lastKm;
    private long lastKmAt;
    private android.speech.tts.TextToSpeech tts;
    private boolean ttsReady;

    static File file(Context c) { return new File(c.getFilesDir(), "rec.csv"); }

    static void start(Context c, String t, boolean reset) { start(c, t, reset, false, "fr", ""); }

    static void start(Context c, String t, boolean reset, boolean v, String lg, String k) {
        voice = v;
        lang = lg == null ? "fr" : lg;
        kind = k == null ? "" : k;
        Intent i = new Intent(c, TrackService.class).setAction("start").putExtra("title", t).putExtra("reset", reset);
        if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i);
        else c.startService(i);
    }

    static void stop(Context c) {
        if (!running) return;
        c.startService(new Intent(c, TrackService.class).setAction("stop"));
    }

    static void pause(Context c, boolean p) {
        long now = System.currentTimeMillis();
        if (p && !paused) pausedAt = now;
        if (!p && paused && pausedAt > 0) {
            pausedTotal += now - pausedAt;
            pausedAt = 0;
        }
        paused = p;
        if (running) c.startService(new Intent(c, TrackService.class).setAction("refresh"));
    }

    @Override
    public IBinder onBind(Intent intent) { return null; }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String a = intent == null ? "start" : String.valueOf(intent.getAction());
        if ("stop".equals(a)) {
            end();
            return START_NOT_STICKY;
        }
        if ("refresh".equals(a)) {
            notifyNow();
            return START_STICKY;
        }
        if (intent != null) {
            title = intent.getStringExtra("title") == null ? "Ruck 365" : intent.getStringExtra("title");
            if (intent.getBooleanExtra("reset", false)) {
                //noinspection ResultOfMethodCallIgnored
                file(this).delete();
                dist = 0;
                last = null;
                paused = false;
                pausedAt = 0;
                pausedTotal = 0;
                lastKm = 0;
                startedAt = System.currentTimeMillis();
                lastKmAt = 0;
            }
        }
        if (startedAt == 0) startedAt = System.currentTimeMillis();
        Notification n = notif();
        try {
            if (Build.VERSION.SDK_INT >= 29) startForeground(NID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION);
            else startForeground(NID, n);
        } catch (Exception e) {
            RuckApp.log(this, "suivi GPS : " + e);
            stopSelf();
            return START_NOT_STICKY;
        }
        running = true;
        if (voice && tts == null) {
            tts = new android.speech.tts.TextToSpeech(this, st -> {
                if (st == android.speech.tts.TextToSpeech.SUCCESS && tts != null) {
                    tts.setLanguage("en".equals(lang) ? Locale.ENGLISH : Locale.FRENCH);
                    ttsReady = true;
                }
            });
        }
        listen();
        return START_STICKY;
    }

    private final LocationListener l = new LocationListener() {
        @Override public void onLocationChanged(@NonNull Location loc) { onFix(loc); }
        @Override public void onProviderEnabled(@NonNull String p) {}
        @Override public void onProviderDisabled(@NonNull String p) {}
        @Override public void onStatusChanged(String p, int s, Bundle b) {}
    };

    private void listen() {
        try {
            if (lm == null) lm = (LocationManager) getSystemService(LOCATION_SERVICE);
            lm.removeUpdates(l);
            if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER))
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0, l, Looper.getMainLooper());
            if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER))
                lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 5000, 0, l, Looper.getMainLooper());
        } catch (SecurityException e) {
            RuckApp.log(this, "suivi GPS refusé : " + e);
        }
    }

    private void onFix(Location loc) {
        Sink s = sink;
        if (s != null) s.onLoc(loc);
        if (paused || !loc.hasAccuracy() || loc.getAccuracy() > 25) return;
        if (last != null) {
            float d = last.distanceTo(loc);
            if (d < 3) return;
            dist += d;
        }
        last = loc;
        try (FileWriter w = new FileWriter(file(this), true)) {
            w.write(String.format(Locale.ROOT, "%d,%.7f,%.7f,%.1f,%s,%s\n", loc.getTime(), loc.getLatitude(), loc.getLongitude(),
                    loc.getAccuracy(), loc.hasAltitude() ? String.format(Locale.ROOT, "%.1f", loc.getAltitude()) : "",
                    loc.hasSpeed() ? String.format(Locale.ROOT, "%.2f", loc.getSpeed()) : ""));
        } catch (Exception e) {
            RuckApp.log(this, "écriture sortie : " + e);
        }
        long now = System.currentTimeMillis();
        if (now - lastNotif > 10_000) notifyNow();
        int km = (int) (dist / 1000);
        if (km > lastKm) {
            long moving = now - startedAt - pausedTotal;
            long split = lastKmAt == 0 ? moving : moving - lastKmAt;
            lastKm = km;
            lastKmAt = moving;
            announce(km, moving / 1000, split / 1000);
        }
    }

    /** Coach vocal : annonce à chaque kilomètre (temps total et dernier kilomètre). */
    private void announce(int km, long sec, long split) {
        if (!voice || !ttsReady || tts == null) return;
        boolean en = "en".equals(lang);
        String total = dur(sec, en), last = dur(split, en);
        String msg;
        if ("velo".equals(kind)) {
            double kmh = split > 0 ? 3600.0 / split : 0;
            msg = en ? String.format(Locale.ENGLISH, "%d kilometres. Time %s. Last kilometre at %.0f kilometres per hour.", km, total, kmh)
                    : String.format(Locale.FRENCH, "%d kilomètre%s. Temps %s. Dernier kilomètre à %.0f kilomètres heure.", km, km > 1 ? "s" : "", total, kmh);
        } else {
            msg = en ? String.format(Locale.ENGLISH, "%d kilometre%s. Time %s. Last kilometre in %s.", km, km > 1 ? "s" : "", total, last)
                    : String.format(Locale.FRENCH, "%d kilomètre%s. Temps %s. Dernier kilomètre en %s.", km, km > 1 ? "s" : "", total, last);
        }
        tts.speak(msg, android.speech.tts.TextToSpeech.QUEUE_ADD, null, "km" + km);
    }

    private static String dur(long s, boolean en) {
        long h = s / 3600, m = s % 3600 / 60, x = s % 60;
        StringBuilder b = new StringBuilder();
        if (h > 0) b.append(h).append(en ? " hours " : " heures ");
        if (m > 0) b.append(m).append(en ? " minutes " : " minutes ");
        if (h == 0) b.append(x).append(en ? " seconds" : " secondes");
        return b.toString().trim();
    }

    private void notifyNow() {
        lastNotif = System.currentTimeMillis();
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm != null) nm.notify(NID, notif());
    }

    private Notification notif() {
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (Build.VERSION.SDK_INT >= 26 && nm != null && nm.getNotificationChannel(CH) == null) {
            NotificationChannel ch = new NotificationChannel(CH, "Sortie en cours", NotificationManager.IMPORTANCE_LOW);
            ch.setDescription("Suivi GPS pendant une sortie ou une navigation");
            nm.createNotificationChannel(ch);
        }
        Intent open = new Intent(this, MainActivity.class).putExtra("go", "rec")
                .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent pi = PendingIntent.getActivity(this, 7, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        long min = (System.currentTimeMillis() - startedAt) / 60000;
        String txt = paused ? "En pause · " + String.format(Locale.FRANCE, "%.2f km", dist / 1000)
                : String.format(Locale.FRANCE, "%.2f km · %d:%02d", dist / 1000, min / 60, min % 60);
        Notification.Builder b = Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(this, CH) : new Notification.Builder(this);
        b.setSmallIcon(R.drawable.ic_mono)
                .setContentTitle(title)
                .setContentText(txt)
                .setContentIntent(pi)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_WORKOUT);
        if (Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE);
        return b.build();
    }

    private void end() {
        try {
            if (lm != null) lm.removeUpdates(l);
        } catch (Exception ignored) {}
        running = false;
        paused = false;
        startedAt = 0;
        if (tts != null) {
            tts.shutdown();
            tts = null;
            ttsReady = false;
        }
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE);
        else stopForeground(true);
        stopSelf();
    }

    @Override
    public void onDestroy() {
        if (tts != null) {
            tts.shutdown();
            tts = null;
            ttsReady = false;
        }
        try {
            if (lm != null) lm.removeUpdates(l);
        } catch (Exception ignored) {}
        running = false;
        super.onDestroy();
    }
}
