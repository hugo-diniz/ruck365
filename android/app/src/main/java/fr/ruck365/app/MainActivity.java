package fr.ruck365.app;

import android.Manifest;
import android.app.NotificationManager;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import androidx.annotation.NonNull;

import java.util.List;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * v3 (Flutter). Le code Android de la v2 est gardé tel quel (COROS, notifications, widget,
 * synchro en arrière-plan) ; l'interface l'appelle par le canal « ruck365/native ».
 * Les données restent dans files/state.json, comme en v2.
 */
public class MainActivity extends FlutterActivity {
    private static final String PREFS = "ruck365";
    private MethodChannel channel;
    private SharedPreferences prefs;
    private final Bridge bridge = new Bridge();
    private final Handler ui = new Handler(Looper.getMainLooper());
    private String initialGo;
    private String pendingGpx;
    private final NearbyRank nearby = new NearbyRank(this, this::send);
    private static final int PICK_GPX = 41, PICK_FILE = 42;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        initialGo = getIntent() != null ? getIntent().getStringExtra("go") : null;
        gpxIntent(getIntent());
        RuckApp.safe(this, "canaux de notification", () -> Reminders.channels(this));
        RuckApp.safe(this, "synchro COROS en arrière-plan", () -> CorosJob.schedule(this));
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "ruck365/native");
        channel.setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "filesDir":
                        result.success(getFilesDir().getAbsolutePath());
                        return;
                    case "share":
                        bridge.share((String) call.arguments);
                        result.success(true);
                        return;
                    case "openUrl":
                        startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse((String) call.arguments)));
                        result.success(true);
                        return;
                    case "initialGpx":
                        result.success(pendingGpx);
                        pendingGpx = null;
                        return;
                    case "initialGo":
                        result.success(initialGo);
                        initialGo = null;
                        return;
                    case "bridge":
                        Map<?, ?> m = (Map<?, ?>) call.arguments;
                        result.success(dispatch((String) m.get("m"), (List<?>) m.get("a")));
                        return;
                    default:
                        result.notImplemented();
                }
            } catch (Throwable e) {
                RuckApp.log(this, "pont " + call.method + " : " + e);
                result.error("native", String.valueOf(e.getMessage()), null);
            }
        });
        Coros.get(this).setListener(json -> send("corosEvent", json));
    }

    /** Appelle la fonction du pont qui porte ce nom (mêmes noms qu'en v2). Liste explicite :
     *  la version publiée renomme les méthodes, une recherche par nom ne marcherait pas. */
    private Object dispatch(String name, List<?> a) {
        java.util.function.IntFunction<String> s = i -> a != null && i < a.size() && a.get(i) != null ? String.valueOf(a.get(i)) : null;
        java.util.function.IntFunction<Double> d = i -> a != null && i < a.size() && a.get(i) instanceof Number ? ((Number) a.get(i)).doubleValue() : 0.0;
        java.util.function.IntPredicate b = i -> a != null && i < a.size() && Boolean.TRUE.equals(a.get(i));
        switch (name) {
            case "getIcon": return bridge.getIcon();
            case "setIcon": bridge.setIcon(s.apply(0)); return null;
            case "share": bridge.share(s.apply(0)); return null;
            case "copy": bridge.copy(s.apply(0)); return null;
            case "backupFile": return bridge.backupFile(s.apply(0), s.apply(1));
            case "keepAwake": bridge.keepAwake(b.test(0)); return null;
            case "beep": bridge.beep(d.apply(0), d.apply(1), d.apply(2), d.apply(3)); return null;
            case "printHtml": bridge.printHtml(s.apply(0), s.apply(1)); return null;
            case "setWidget": bridge.setWidget(s.apply(0)); return null;
            case "takeWidgetActions": return bridge.takeWidgetActions();
            case "takeCorosPending": return bridge.takeCorosPending();
            case "setCorosKnown": bridge.setCorosKnown(s.apply(0)); return null;
            case "setCorosBackground": bridge.setCorosBackground(b.test(0)); return null;
            case "lastCrash": return bridge.lastCrash();
            case "setNotifs": bridge.setNotifs(s.apply(0)); return null;
            case "markState": bridge.markState(s.apply(0)); return null;
            case "notifAllowed": return bridge.notifAllowed();
            case "notifRequest": bridge.notifRequest(); return null;
            case "notifSettings": bridge.notifSettings(); return null;
            case "notifTest": bridge.notifTest(s.apply(0), s.apply(1), s.apply(2)); return null;
            case "notifDiag": return Reminders.diag(this);
            case "log": RuckApp.log(this, String.valueOf(s.apply(0))); return null;
            case "notifSoon": Reminders.testSoon(this, s.apply(0), s.apply(1)); return null;
            case "exactSettings": ui.post(() -> {
                try {
                    if (Build.VERSION.SDK_INT >= 31)
                        startActivity(new Intent(android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + getPackageName())));
                } catch (Exception e) {
                    openNotifSettings();
                }
            }); return null;
            case "batterySettings": ui.post(() -> {
                try {
                    startActivity(new Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS));
                } catch (Exception e) {
                    openNotifSettings();
                }
            }); return null;
            case "corosState": return bridge.corosState();
            case "pickGpx": bridge.pickGpx(); return null;
            case "pickFile": ui.post(() -> pick(PICK_FILE)); return null;
            case "locStart": ui.post(() -> {
                locTitle = s.apply(0) == null ? "Ruck 365" : s.apply(0);
                locReset = b.test(1);
                locVoice = b.test(2);
                locLang = s.apply(3) == null ? "fr" : s.apply(3);
                locKind = s.apply(4) == null ? "" : s.apply(4);
                locWanted = true;
                locBegin();
            }); return null;
            case "compassStop": ui.post(() -> { locWanted = false; compassEnd(); }); return null;
            case "trkPause": TrackService.pause(this, b.test(0)); return null;
            case "trkRead": return trkRead();
            case "trkState": return "{\"running\":" + TrackService.running + ",\"paused\":" + TrackService.paused + ",\"since\":" + TrackService.startedAt + "}";
            case "nbStart": ui.post(() -> nearby.start(s.apply(0), s.apply(1))); return null;
            case "nbCode": ui.post(() -> nearby.setCode(s.apply(0))); return null;
            case "nbStop": ui.post(() -> nearby.stop()); return null;
            case "nbRequest": ui.post(() -> nearby.request(s.apply(0))); return null;
            case "nbAnswer": ui.post(() -> nearby.answer(s.apply(0), b.test(1))); return null;
            case "nbBluetooth": ui.post(() -> nearby.askBluetooth()); return null;
            case "scanQr": ui.post(this::scanQr); return null;
            case "locStop": bridge.locStop(); return null;
            case "trkStop": bridge.locStop(); return null;
            case "corosConnect": bridge.corosConnect(s.apply(0) == null ? "" : s.apply(0)); return null;
            case "corosDisconnect": bridge.corosDisconnect(); return null;
            case "corosCall": bridge.corosCall(s.apply(0), s.apply(1), s.apply(2)); return null;
            case "corosLog": return bridge.corosLog();
            default: throw new IllegalArgumentException("pont : " + name);
        }
    }

    private void send(String method, Object arg) {
        ui.post(() -> {
            if (channel != null) channel.invokeMethod(method, arg);
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (TrackService.running) TrackService.sink = this::sendLoc;
        send("resume", null);
    }

    @Override
    protected void onNewIntent(@NonNull Intent intent) {
        super.onNewIntent(intent);
        gpxIntent(intent);
        String go = intent.getStringExtra("go");
        if (go != null && go.matches("[a-z]+(:[a-z]+:[A-Za-z0-9-]+)?")) send("go", go);
    }

    /* ---------- fichiers GPX : sélecteur Android, ou « Ouvrir avec Ruck 365 » ---------- */

    private void gpxIntent(Intent it) {
        if (it == null) return;
        Uri u = null;
        if (Intent.ACTION_VIEW.equals(it.getAction())) u = it.getData();
        if (Intent.ACTION_SEND.equals(it.getAction())) u = it.getParcelableExtra(Intent.EXTRA_STREAM);
        if (u != null) readGpx(u, true);
    }

    private void pick(int code) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("*/*");
        try {
            startActivityForResult(i, code);
        } catch (Exception e) {
            RuckApp.log(this, "sélecteur : " + e);
        }
    }

    private void readGpx(Uri u, boolean cold) {
        readText(u, cold, "gpxFile");
    }

    private void readText(Uri u, boolean cold, String event) {
        new Thread(() -> {
            try (java.io.InputStream in = getContentResolver().openInputStream(u)) {
                if (in == null) return;
                java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
                byte[] buf = new byte[65536];
                int n, tot = 0;
                while ((n = in.read(buf)) > 0) {
                    bo.write(buf, 0, n);
                    tot += n;
                    if (tot > 40 * 1024 * 1024) break;
                }
                String txt = bo.toString("UTF-8");
                if (cold && "gpxFile".equals(event)) pendingGpx = txt;
                else send(event, txt);
            } catch (Exception e) {
                RuckApp.log(this, "lecture GPX : " + e);
            }
        }).start();
    }

    /* ---------- position GPS pour la navigation (au premier plan, écran allumé) ---------- */

    private android.location.LocationManager lm;
    private android.location.LocationListener locL;
    private android.hardware.SensorEventListener headL;
    private boolean locWanted, locReset;
    private String locTitle = "Ruck 365", locLang = "fr", locKind = "";
    private boolean locVoice;
    private long lastHead;

    private void locBegin() {
        if (!locWanted) return;
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED
                && checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION}, 8);
            return;
        }
        try {
            lm = (android.location.LocationManager) getSystemService(LOCATION_SERVICE);
            if (lm == null) return;
            if (!lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)
                    && !lm.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER)) send("locOff", null);
            if (locL == null) locL = new android.location.LocationListener() {
                @Override public void onLocationChanged(@NonNull android.location.Location l) { sendLoc(l); }
                @Override public void onProviderEnabled(@NonNull String p) {}
                @Override public void onProviderDisabled(@NonNull String p) {
                    if (lm != null && !lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)) send("locOff", null);
                }
                @Override public void onStatusChanged(String p, int st, Bundle b) {}
            };
            android.location.Location best = null;
            for (String p : lm.getProviders(true)) {
                android.location.Location l = lm.getLastKnownLocation(p);
                if (l != null && (best == null || l.getTime() > best.getTime())) best = l;
            }
            if (best != null && System.currentTimeMillis() - best.getTime() < 10 * 60_000) sendLoc(best);
            // suivi au premier plan : continue écran éteint (notification « sortie en cours »)
            TrackService.sink = this::sendLoc;
            if (!TrackService.running || locReset) TrackService.start(this, locTitle, locReset, locVoice, locLang, locKind);
            locReset = false;
        } catch (SecurityException e) {
            send("locDenied", null);
        } catch (Exception e) {
            RuckApp.log(this, "GPS : " + e);
        }
        // boussole : direction du téléphone
        try {
            android.hardware.SensorManager sm = (android.hardware.SensorManager) getSystemService(SENSOR_SERVICE);
            android.hardware.Sensor rv = sm == null ? null : sm.getDefaultSensor(android.hardware.Sensor.TYPE_ROTATION_VECTOR);
            if (rv != null && headL == null) {
                headL = new android.hardware.SensorEventListener() {
                    final float[] r = new float[9], o = new float[3];
                    @Override public void onSensorChanged(android.hardware.SensorEvent ev) {
                        long now = System.currentTimeMillis();
                        if (now - lastHead < 250) return;
                        lastHead = now;
                        android.hardware.SensorManager.getRotationMatrixFromVector(r, ev.values);
                        android.hardware.SensorManager.getOrientation(r, o);
                        double deg = Math.toDegrees(o[0]);
                        int rot = getWindowManager().getDefaultDisplay().getRotation();
                        deg += rot * 90;
                        send("heading", (deg % 360 + 360) % 360);
                    }
                    @Override public void onAccuracyChanged(android.hardware.Sensor s, int a) {}
                };
                sm.registerListener(headL, rv, android.hardware.SensorManager.SENSOR_DELAY_UI);
            }
        } catch (Exception e) {
            RuckApp.log(this, "boussole : " + e);
        }
    }

    private void sendLoc(android.location.Location l) {
        send("loc", l.getLatitude() + "," + l.getLongitude() + "," + (l.hasAccuracy() ? l.getAccuracy() : 50) + ","
                + (l.hasBearing() ? l.getBearing() : -1) + "," + (l.hasSpeed() ? l.getSpeed() : -1) + ","
                + (l.hasAltitude() ? l.getAltitude() : "") + "," + l.getTime());
    }

    /** Arrête seulement la boussole (le suivi GPS continue dans le service). */
    private void compassEnd() {
        try {
            android.hardware.SensorManager sm = (android.hardware.SensorManager) getSystemService(SENSOR_SERVICE);
            if (sm != null && headL != null) sm.unregisterListener(headL);
        } catch (Exception ignored) {}
        headL = null;
    }

    private String trkRead() {
        java.io.File f = TrackService.file(this);
        if (!f.exists()) return "";
        try (java.io.FileInputStream in = new java.io.FileInputStream(f)) {
            byte[] b = new byte[(int) Math.min(f.length(), 30L * 1024 * 1024)];
            int n = 0, r;
            while (n < b.length && (r = in.read(b, n, b.length - n)) > 0) n += r;
            return new String(b, 0, n, java.nio.charset.StandardCharsets.UTF_8);
        } catch (Exception e) {
            return "";
        }
    }

    private void locEnd() {
        TrackService.sink = null;
        TrackService.stop(this);
        try {
            android.hardware.SensorManager sm = (android.hardware.SensorManager) getSystemService(SENSOR_SERVICE);
            if (sm != null && headL != null) sm.unregisterListener(headL);
        } catch (Exception ignored) {}
        headL = null;
    }

    @Override
    public void onRequestPermissionsResult(int code, @NonNull String[] perms, @NonNull int[] res) {
        super.onRequestPermissionsResult(code, perms, res);
        if (code == NearbyRank.PERM_CODE) {
            nearby.onPermResult(res);
            return;
        }
        if (code != 8) return;
        boolean ok = false;
        for (int r : res) ok |= r == PackageManager.PERMISSION_GRANTED;
        if (ok) locBegin();
        else send("locDenied", null);
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == NearbyRank.BT_CODE) nearby.onBtResult();
        if (requestCode == PICK_GPX && resultCode == RESULT_OK && data != null && data.getData() != null) readGpx(data.getData(), false);
        if (requestCode == PICK_FILE) {
            if (resultCode == RESULT_OK && data != null && data.getData() != null) readText(data.getData(), false, "pickedFile");
            else send("pickedFile", "");
        }
    }

    /** QR code d'un pote, lu par le scanner de Google Play services (sans autorisation caméra). */
    private void scanQr() {
        try {
            com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions o =
                    new com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions.Builder()
                            .setBarcodeFormats(com.google.mlkit.vision.barcode.common.Barcode.FORMAT_QR_CODE)
                            .build();
            com.google.mlkit.vision.codescanner.GmsBarcodeScanning.getClient(this, o).startScan()
                    .addOnSuccessListener(bc -> send("qrScan", bc.getRawValue()))
                    .addOnCanceledListener(() -> send("qrScan", ""))
                    .addOnFailureListener(e -> send("qrErr", String.valueOf(e.getMessage())));
        } catch (Exception e) {
            send("qrErr", String.valueOf(e.getMessage()));
        }
    }

    @Override
    protected void onDestroy() {
        nearby.stop();
        // le suivi GPS d'une sortie continue même si l'écran de l'app est fermé
        TrackService.sink = null;
        compassEnd();
        Coros.get(this).setListener(null);
        super.onDestroy();
    }

    private void openNotifSettings() {
        try {
            Intent i = new Intent("android.settings.APP_NOTIFICATION_SETTINGS");
            i.putExtra("android.provider.extra.APP_PACKAGE", getPackageName());
            startActivity(i);
        } catch (Exception e) {
            try {
                startActivity(new Intent("android.settings.APPLICATION_DETAILS_SETTINGS",
                        Uri.parse("package:" + getPackageName())));
            } catch (Exception ignored) { }
        }
    }

    private ComponentName alias(String name) {
        return new ComponentName(this, getPackageName() + "." + name);
    }

    /* ---------- bips du minuteur : onde carrée générée, sans fichier son ---------- */
    private final ScheduledExecutorService beeper = Executors.newSingleThreadScheduledExecutor();

    private void playBeep(double freq, double dur, double vol) {
        try {
            int rate = 44100, n = Math.max(1, (int) (rate * dur));
            short[] pcm = new short[n];
            double period = rate / Math.max(50, freq);
            int ramp = Math.min(n / 4, rate / 200);
            for (int i = 0; i < n; i++) {
                double env = Math.min(1, Math.min(i / (double) Math.max(1, ramp), (n - i) / (double) Math.max(1, ramp)));
                double s = ((i % period) < period / 2 ? 1 : -1) * vol * env;
                pcm[i] = (short) (s * 32767 * 0.95);
            }
            AudioTrack t = new AudioTrack.Builder()
                    .setAudioAttributes(new AudioAttributes.Builder()
                            // volume « alarme » : audible même téléphone en silencieux ou volume système bas
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    .setAudioFormat(new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(rate).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                    .setBufferSizeInBytes(n * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build();
            t.write(pcm, 0, n);
            t.play();
            beeper.schedule(t::release, (long) (dur * 1000) + 300, TimeUnit.MILLISECONDS);
        } catch (Throwable ignored) { }
    }

    /* ---------- impression du rapport (PDF) : page HTML dans une WebView hors écran ---------- */
    private WebView printView;

    private void printHtml(String title, String html) {
        ui.post(() -> {
            printView = new WebView(this);
            printView.setWebViewClient(new WebViewClient() {
                @Override
                public void onPageFinished(WebView v, String url) {
                    android.print.PrintManager pm = (android.print.PrintManager) getSystemService(Context.PRINT_SERVICE);
                    if (pm != null) pm.print(title, v.createPrintDocumentAdapter(title), new android.print.PrintAttributes.Builder().build());
                }
            });
            printView.loadDataWithBaseURL(null, html, "text/html", "utf-8", null);
        });
    }

    /** Mêmes fonctions que le pont JavaScript de la v2. */
    public class Bridge {
        public String getIcon() {
            int state = getPackageManager().getComponentEnabledSetting(alias("IconNothing"));
            return state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ? "nothing" : "classic";
        }

        public void setIcon(String which) {
            boolean nothing = "nothing".equals(which);
            if (nothing == "nothing".equals(getIcon())) return;
            PackageManager pm = getPackageManager();
            pm.setComponentEnabledSetting(alias(nothing ? "IconNothing" : "IconClassic"),
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP);
            pm.setComponentEnabledSetting(alias(nothing ? "IconClassic" : "IconNothing"),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP);
        }

        public void share(String text) {
            ui.post(() -> {
                Intent send = new Intent(Intent.ACTION_SEND);
                send.setType("text/plain");
                send.putExtra(Intent.EXTRA_TEXT, text);
                try {
                    startActivity(Intent.createChooser(send, "Ruck 365"));
                } catch (Exception ignored) { }
            });
        }

        public void copy(String text) {
            ui.post(() -> {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                if (cm != null) cm.setPrimaryClip(ClipData.newPlainText("Ruck 365", text));
            });
        }

        public String backupFile(String name, String json) {
            byte[] b = json.getBytes(java.nio.charset.StandardCharsets.UTF_8);
            try {
                if (Build.VERSION.SDK_INT >= 29) {
                    android.content.ContentValues v = new android.content.ContentValues();
                    v.put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name);
                    v.put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "application/json");
                    v.put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH, "Download/Ruck365");
                    Uri u = getContentResolver().insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
                    if (u == null) throw new java.io.IOException("insert");
                    try (java.io.OutputStream o = getContentResolver().openOutputStream(u)) {
                        if (o == null) throw new java.io.IOException("open");
                        o.write(b);
                    }
                    return "Download/Ruck365/" + name;
                }
                java.io.File dir = new java.io.File(getExternalFilesDir(null), "sauvegardes");
                //noinspection ResultOfMethodCallIgnored
                dir.mkdirs();
                java.io.File f = new java.io.File(dir, name);
                try (java.io.FileOutputStream o = new java.io.FileOutputStream(f)) {
                    o.write(b);
                }
                return f.getAbsolutePath();
            } catch (Exception e) {
                return "";
            }
        }

        public void keepAwake(boolean on) {
            ui.post(() -> {
                if (on) getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                else getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            });
        }

        public void beep(double freq, double dur, double at, double vol) {
            beeper.schedule(() -> playBeep(freq, dur, vol), Math.max(0, (long) (at * 1000)), TimeUnit.MILLISECONDS);
        }

        public void printHtml(String title, String html) {
            MainActivity.this.printHtml(title, html);
        }

        public void setWidget(String json) {
            prefs.edit().putString("widget", json).apply();
            RuckApp.safe(MainActivity.this, "widget", () -> RuckWidget.updateAll(MainActivity.this));
        }

        public String takeWidgetActions() {
            String a = prefs.getString("widget_actions", "");
            prefs.edit().remove("widget_actions").apply();
            return a;
        }

        public String takeCorosPending() {
            return CorosJob.take(MainActivity.this);
        }

        public void setCorosKnown(String csv) {
            prefs.edit().putString("coros_known", csv == null ? "" : csv).apply();
        }

        public void setCorosBackground(boolean on) {
            prefs.edit().putBoolean("coros_bg", on).apply();
            RuckApp.safe(MainActivity.this, "synchro COROS en arrière-plan", () -> CorosJob.schedule(MainActivity.this));
        }

        public String lastCrash() {
            return RuckApp.take(MainActivity.this);
        }

        public void setNotifs(String planJson) {
            RuckApp.safe(MainActivity.this, "notifications", () -> Reminders.setPlan(MainActivity.this, planJson));
        }

        public void markState(String json) {
            prefs.edit().putString("notif_state", json == null ? "{}" : json).apply();
        }

        public boolean notifAllowed() {
            if (Build.VERSION.SDK_INT >= 33
                    && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false;
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            return nm == null || nm.areNotificationsEnabled();
        }

        public void notifRequest() {
            ui.post(() -> {
                if (Build.VERSION.SDK_INT >= 33
                        && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        && !prefs.getBoolean("notif_asked", false)) {
                    prefs.edit().putBoolean("notif_asked", true).apply();
                    requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7);
                } else {
                    openNotifSettings();
                }
            });
        }

        public void notifSettings() {
            ui.post(MainActivity.this::openNotifSettings);
        }

        public void notifTest(String channel, String title, String body) {
            Reminders.show(MainActivity.this, 99, channel == null || channel.isEmpty() ? "rappels" : channel, title, body, "");
        }

        public String corosState() {
            return Coros.get(MainActivity.this).state();
        }

        public void pickGpx() {
            ui.post(() -> {
                Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                i.addCategory(Intent.CATEGORY_OPENABLE);
                i.setType("*/*");
                try {
                    startActivityForResult(i, PICK_GPX);
                } catch (Exception e) {
                    RuckApp.log(MainActivity.this, "sélecteur GPX : " + e);
                }
            });
        }

        public void locStart() {
            ui.post(() -> {
                locWanted = true;
                locBegin();
            });
        }

        public void locStop() {
            ui.post(() -> {
                locWanted = false;
                locEnd();
            });
        }

        public void corosConnect(String region) {
            Coros.get(MainActivity.this).connect(region);
        }

        public void corosDisconnect() {
            Coros.get(MainActivity.this).disconnect();
        }

        public void corosCall(String id, String tool, String argsJson) {
            Coros.get(MainActivity.this).call(id, tool, argsJson);
        }

        public String corosLog() {
            return Coros.get(MainActivity.this).log();
        }
    }
}
