package fr.ruck365.app;

import android.app.Application;
import android.content.Context;

import java.io.File;
import java.io.FileOutputStream;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Enregistre la cause de tout plantage (pile d'appels) dans files/crash.txt avant que le système
 * ferme l'app. L'app l'affiche à l'ouverture suivante pour qu'on puisse le copier et le corriger.
 */
public class RuckApp extends Application {

    @Override
    public void onCreate() {
        super.onCreate();
        final Thread.UncaughtExceptionHandler prev = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((t, e) -> {
            StringWriter sw = new StringWriter();
            e.printStackTrace(new PrintWriter(sw));
            log(this, "plantage (thread " + t.getName() + ")\n" + sw);
            if (prev != null) prev.uncaughtException(t, e);
        });
    }

    /** Ajoute une entrée datée au journal de plantage (gardé court). */
    static void log(Context c, String msg) {
        try {
            File f = new File(c.getFilesDir(), "crash.txt");
            String head = "";
            if (f.exists() && f.length() < 20000) {
                head = new String(java.nio.file.Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            }
            String v = "?";
            try {
                v = c.getPackageManager().getPackageInfo(c.getPackageName(), 0).versionName;
            } catch (Exception ignored) { }
            String line = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.ROOT).format(new Date())
                    + " · v" + v + " · Android " + android.os.Build.VERSION.SDK_INT + " · " + android.os.Build.MODEL + "\n" + msg + "\n\n";
            try (FileOutputStream o = new FileOutputStream(f)) {
                o.write((head + line).getBytes(StandardCharsets.UTF_8));
            }
        } catch (Exception ignored) { }
    }

    /** Lit puis efface le journal. */
    static String take(Context c) {
        try {
            File f = new File(c.getFilesDir(), "crash.txt");
            if (!f.exists()) return "";
            String s = new String(java.nio.file.Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            //noinspection ResultOfMethodCallIgnored
            f.delete();
            return s;
        } catch (Exception e) {
            return "";
        }
    }

    /** Exécute une étape de démarrage sans laisser une erreur fermer l'app. */
    static void safe(Context c, String what, Runnable r) {
        try {
            r.run();
        } catch (Throwable e) {
            StringWriter sw = new StringWriter();
            e.printStackTrace(new PrintWriter(sw));
            log(c, "erreur évitée : " + what + "\n" + sw);
        }
    }
}
