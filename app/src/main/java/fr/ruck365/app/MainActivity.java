package fr.ruck365.app;

import android.app.Activity;
import android.app.NotificationManager;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.Manifest;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;


import androidx.webkit.WebViewAssetLoader;

/**
 * Ruck 365 : une seule activité qui affiche le calendrier (assets/index.html)
 * dans une WebView, avec un petit pont JavaScript « Ruck » pour :
 *  - le retour haptique à la validation d'une séance,
 *  - le choix de l'icône (classique ou Nothing) via deux activity-alias,
 *  - la couleur des barres système selon le thème choisi dans l'app,
 *  - le partage du code de classement (WhatsApp, SMS…) et la copie dans le presse-papiers,
 *  - les notifications (rappel du jour, routine pompes, programme, objectif de la semaine),
 *  - la liaison avec la montre COROS (serveur MCP officiel, voir {@link Coros}).
 */
public class MainActivity extends Activity {

    private static final String HOST = "appassets.androidplatform.net";
    private static final String START_URL = "https://" + HOST + "/assets/index.html";
    private static final String PREFS = "ruck365";
    private static final int PAPER = Color.parseColor("#F2F2F0");
    private static final int BLACK = Color.parseColor("#000000");

    private WebView web;
    private FrameLayout root;
    private SharedPreferences prefs;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences(PREFS, MODE_PRIVATE);

        root = new FrameLayout(this);
        // bord à bord : la page passe sous la barre d'état et autour de la caméra ;
        // la hauteur de cette zone est donnée à la page (--sat), la barre du bas reste en marge
        edgeToEdge();
        web = new WebView(this);
        root.addView(web, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);
        applyBars();

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        // taille de police du téléphone respectée, plafonnée pour garder la mise en page
        float fs = getResources().getConfiguration().fontScale;
        s.setTextZoom(Math.round(Math.max(0.85f, Math.min(1.3f, fs)) * 100));

        final WebViewAssetLoader loader = new WebViewAssetLoader.Builder()
                .addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this))
                .build();

        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return loader.shouldInterceptRequest(request.getUrl());
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                pushInsets();
            }

            @Override
            public boolean onRenderProcessGone(WebView view, android.webkit.RenderProcessGoneDetail detail) {
                return renderGone(detail != null && detail.didCrash());
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri u = request.getUrl();
                if (HOST.equals(u.getHost())) return false;
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, u));
                } catch (Exception ignored) { }
                return true;
            }
        });
        web.setBackgroundColor(isDark() ? BLACK : PAPER);
        web.addJavascriptInterface(new Bridge(), "Ruck");
        Coros.get(this).setListener(this::toJs);
        String go = getIntent() != null ? getIntent().getStringExtra("go") : null;
        web.loadUrl(START_URL + (go != null && go.matches("[a-z]+") ? "#" + go : ""));
        RuckApp.safe(this, "canaux de notification", () -> Reminders.channels(this));
        RuckApp.safe(this, "synchro COROS en arrière-plan", () -> CorosJob.schedule(this));
        if (Build.VERSION.SDK_INT >= 33) {
            // geste retour prédictif (Android 13+)
            RuckApp.safe(this, "geste retour", () -> getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::handleBack));
        }
    }

    private int satPx = 0, sabPx = 0;

    @SuppressWarnings("deprecation")
    private void edgeToEdge() {
        Window w = getWindow();
        RuckApp.safe(this, "bord à bord", () -> {
            if (Build.VERSION.SDK_INT >= 28) {
                android.view.WindowManager.LayoutParams lp = w.getAttributes();
                lp.layoutInDisplayCutoutMode = Build.VERSION.SDK_INT >= 30
                        ? android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                        : android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
                w.setAttributes(lp);
            }
            if (Build.VERSION.SDK_INT >= 30) {
                w.setDecorFitsSystemWindows(false);
            } else {
                View d = w.getDecorView();
                d.setSystemUiVisibility(d.getSystemUiVisibility() | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN);
            }
            if (Build.VERSION.SDK_INT < 35) w.setStatusBarColor(Color.TRANSPARENT);
        });
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            int top, bottom, left, right;
            if (Build.VERSION.SDK_INT >= 30) {
                android.graphics.Insets bars = ins.getInsets(android.view.WindowInsets.Type.systemBars()
                        | android.view.WindowInsets.Type.displayCutout());
                android.graphics.Insets ime = ins.getInsets(android.view.WindowInsets.Type.ime());
                top = bars.top; left = bars.left; right = bars.right;
                // la barre d'onglets passe sous la barre de navigation ; le clavier, lui, fait remonter la page
                sabPx = ime.bottom > 0 ? 0 : bars.bottom;
                bottom = ime.bottom > 0 ? ime.bottom : 0;
            } else {
                top = ins.getSystemWindowInsetTop(); left = ins.getSystemWindowInsetLeft();
                right = ins.getSystemWindowInsetRight(); bottom = ins.getSystemWindowInsetBottom();
            }
            v.setPadding(left, 0, right, bottom);
            satPx = top;
            pushInsets();
            return ins;
        });
    }

    /** Hauteur de la zone barre d'état / caméra, en pixels CSS. */
    private void pushInsets() {
        if (web == null) return;
        float dp = getResources().getDisplayMetrics().density;
        float k = dp > 0 ? dp : 1;
        int t = Math.round(satPx / k), b = Math.round(sabPx / k);
        web.evaluateJavascript("(function(s){s.setProperty('--sat','" + t + "px');s.setProperty('--sab','" + b + "px')})(document.documentElement.style)", null);
    }

    /** Le moteur de la WebView s'est arrêté (mémoire, plantage) : on recharge au lieu de fermer l'app. */
    private boolean renderGone(boolean crashed) {
        RuckApp.log(this, "moteur d'affichage arrêté (" + (crashed ? "plantage" : "mémoire") + ")");
        if (web != null) {
            root.removeView(web);
            web.destroy();
            web = null;
        }
        recreate();
        return true;
    }

    private void handleBack() {
        if (web == null) { finish(); return; }
        web.evaluateJavascript("window.ruckBack?window.ruckBack():false", value -> {
            if (!"true".equals(value)) finish();
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (web != null) web.evaluateJavascript("window.ruckResume&&window.ruckResume()", null);
    }

    /** Notification touchée alors que l'app est ouverte : on va à la bonne vue. */
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        String go = intent != null ? intent.getStringExtra("go") : null;
        if (web != null && go != null && go.matches("[a-z]+")) {
            web.evaluateJavascript("window.ruckGo&&window.ruckGo('" + go + "')", null);
        }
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

    /** Événement COROS vers le JavaScript : window.corosEvent({...}). */
    private void toJs(String json) {
        final String js = "window.corosEvent&&window.corosEvent("
                + json.replace("\u2028", "\\u2028").replace("\u2029", "\\u2029") + ")";
        runOnUiThread(() -> {
            if (web != null) web.evaluateJavascript(js, null);
        });
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        web.evaluateJavascript("window.ruckBack?window.ruckBack():false", value -> {
            if (!"true".equals(value)) MainActivity.super.onBackPressed();
        });
    }

    @Override
    protected void onDestroy() {
        Coros.get(this).setListener(null);
        if (web != null) {
            web.destroy();
            web = null;
        }
        super.onDestroy();
    }

    /** Thème effectif : réglage de l'app, sinon celui du système. */
    private boolean isDark() {
        String t = prefs.getString("theme", "auto");
        if ("dark".equals(t)) return true;
        if ("light".equals(t)) return false;
        int mode = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        return mode == Configuration.UI_MODE_NIGHT_YES;
    }

    @SuppressWarnings("deprecation")
    private void applyBars() {
        boolean dark = isDark();
        int bg = dark ? BLACK : PAPER;
        root.setBackgroundColor(bg);
        if (web != null) web.setBackgroundColor(bg);
        Window w = getWindow();
        if (Build.VERSION.SDK_INT < 35) {
            w.setStatusBarColor(Color.TRANSPARENT);
            w.setNavigationBarColor(bg);
        }
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = w.getInsetsController();
            if (c != null) {
                int light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                        | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                c.setSystemBarsAppearance(dark ? 0 : light, light);
            }
        } else {
            View d = w.getDecorView();
            int flags = d.getSystemUiVisibility();
            int light = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            d.setSystemUiVisibility(dark ? (flags & ~light) : (flags | light));
        }
    }

    private ComponentName alias(String name) {
        return new ComponentName(this, getPackageName() + "." + name);
    }

    /** Pont appelé depuis le JavaScript sous le nom window.Ruck. */
    public class Bridge {

        @JavascriptInterface
        public void haptic() {
            runOnUiThread(() -> {
                if (web == null) return;
                int effect = Build.VERSION.SDK_INT >= 30
                        ? HapticFeedbackConstants.CONFIRM
                        : HapticFeedbackConstants.LONG_PRESS;
                web.performHapticFeedback(effect);
            });
        }

        @JavascriptInterface
        public String getIcon() {
            int state = getPackageManager().getComponentEnabledSetting(alias("IconNothing"));
            return state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ? "nothing" : "classic";
        }

        @JavascriptInterface
        public void setIcon(String which) {
            boolean nothing = "nothing".equals(which);
            if (nothing == "nothing".equals(getIcon())) return;
            PackageManager pm = getPackageManager();
            // on active d'abord la nouvelle icône, puis on désactive l'ancienne :
            // il y a toujours au moins une entrée dans le lanceur
            pm.setComponentEnabledSetting(alias(nothing ? "IconNothing" : "IconClassic"),
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP);
            pm.setComponentEnabledSetting(alias(nothing ? "IconClassic" : "IconNothing"),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP);
        }

        @JavascriptInterface
        public void share(String text) {
            runOnUiThread(() -> {
                Intent send = new Intent(Intent.ACTION_SEND);
                send.setType("text/plain");
                send.putExtra(Intent.EXTRA_TEXT, text);
                try {
                    startActivity(Intent.createChooser(send, "Partager"));
                } catch (Exception ignored) { }
            });
        }

        @JavascriptInterface
        public void copy(String text) {
            runOnUiThread(() -> {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                if (cm != null) cm.setPrimaryClip(ClipData.newPlainText("Ruck 365", text));
            });
        }

        /* ---- Données : copie de secours et sauvegardes ---- */

        /** Copie de l'état dans les fichiers de l'app (incluse dans la sauvegarde Android). */
        @JavascriptInterface
        public void persist(String json) {
            try {
                java.io.File tmp = new java.io.File(getFilesDir(), "state.tmp");
                try (java.io.FileOutputStream o = new java.io.FileOutputStream(tmp)) {
                    o.write(json.getBytes(java.nio.charset.StandardCharsets.UTF_8));
                }
                //noinspection ResultOfMethodCallIgnored
                tmp.renameTo(new java.io.File(getFilesDir(), "state.json"));
            } catch (Exception ignored) { }
        }

        /** État de secours si la WebView a été vidée (ou après une restauration Android). */
        @JavascriptInterface
        public String restore() {
            try {
                java.io.File f = new java.io.File(getFilesDir(), "state.json");
                if (!f.exists()) return "";
                return new String(java.nio.file.Files.readAllBytes(f.toPath()), java.nio.charset.StandardCharsets.UTF_8);
            } catch (Exception e) {
                return "";
            }
        }

        /** Sauvegarde dans Téléchargements/Ruck365 (Android 10+) ou le dossier de l'app. Renvoie l'emplacement. */
        @JavascriptInterface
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
                try (java.io.FileOutputStream o = new java.io.FileOutputStream(f)) { o.write(b); }
                return f.getAbsolutePath();
            } catch (Exception e) {
                return "";
            }
        }

        /** Écran allumé pendant un minuteur. */
        @JavascriptInterface
        public void keepAwake(boolean on) {
            runOnUiThread(() -> {
                if (on) getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                else getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            });
        }

        /** Impression / enregistrement PDF de la page affichée (rapport). */
        @JavascriptInterface
        public void printPage(String title) {
            runOnUiThread(() -> {
                if (web == null) return;
                android.print.PrintManager pm = (android.print.PrintManager) getSystemService(Context.PRINT_SERVICE);
                if (pm == null) return;
                pm.print(title, web.createPrintDocumentAdapter(title), new android.print.PrintAttributes.Builder().build());
            });
        }

        /** Données du widget (JSON préparé par l'app). */
        @JavascriptInterface
        public void setWidget(String json) {
            prefs.edit().putString("widget", json).apply();
            RuckApp.safe(MainActivity.this, "widget", () -> RuckWidget.updateAll(MainActivity.this));
        }

        /** Actions faites depuis le widget, à appliquer par l'app (puis effacées). */
        @JavascriptInterface
        public String takeWidgetActions() {
            String a = prefs.getString("widget_actions", "");
            prefs.edit().remove("widget_actions").apply();
            return a;
        }

        /** Séances trouvées par la synchro en arrière-plan (réponses brutes), puis effacées. */
        @JavascriptInterface
        public String takeCorosPending() {
            return CorosJob.take(MainActivity.this);
        }

        /** Identifiants COROS déjà connus de l'app, pour ne notifier que les nouveautés. */
        @JavascriptInterface
        public void setCorosKnown(String csv) {
            prefs.edit().putString("coros_known", csv == null ? "" : csv).apply();
        }

        @JavascriptInterface
        public void setCorosBackground(boolean on) {
            prefs.edit().putBoolean("coros_bg", on).apply();
            RuckApp.safe(MainActivity.this, "synchro COROS en arrière-plan", () -> CorosJob.schedule(MainActivity.this));
        }

        /** Journal de plantage de la session précédente (puis effacé). */
        @JavascriptInterface
        public String lastCrash() {
            return RuckApp.take(MainActivity.this);
        }

        @JavascriptInterface
        public void setTheme(String theme) {
            prefs.edit().putString("theme", theme).apply();
            runOnUiThread(MainActivity.this::applyBars);
        }

        /* ---- Notifications (toutes) ---- */

        /** Plan complet des notifications (JSON), voir {@link Reminders}. */
        @JavascriptInterface
        public void setNotifs(String planJson) {
            RuckApp.safe(MainActivity.this, "notifications", () -> Reminders.setPlan(MainActivity.this, planJson));
        }

        /** État du jour pour sauter les notifications inutiles : {date, active, am, pm, prog, week, weekOk}. */
        @JavascriptInterface
        public void markState(String json) {
            prefs.edit().putString("notif_state", json == null ? "{}" : json).apply();
        }

        @JavascriptInterface
        public boolean notifAllowed() {
            if (Build.VERSION.SDK_INT >= 33
                    && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false;
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            return nm == null || nm.areNotificationsEnabled();
        }

        /** Demande l'autorisation (Android 13+), sinon ouvre les réglages de notifications de l'app. */
        @JavascriptInterface
        public void notifRequest() {
            runOnUiThread(() -> {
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

        @JavascriptInterface
        public void notifSettings() {
            runOnUiThread(MainActivity.this::openNotifSettings);
        }

        @JavascriptInterface
        public void notifTest(String channel, String title, String body) {
            Reminders.show(MainActivity.this, 99, channel == null || channel.isEmpty() ? "rappels" : channel, title, body, "");
        }

        /* ---- COROS ---- */

        @JavascriptInterface
        public String corosState() {
            return Coros.get(MainActivity.this).state();
        }

        @JavascriptInterface
        public void corosConnect(String region) {
            Coros.get(MainActivity.this).connect(region);
        }

        @JavascriptInterface
        public void corosDisconnect() {
            Coros.get(MainActivity.this).disconnect();
        }

        /** Appel d'outil MCP ; réponse asynchrone via corosEvent({type:"result", id, …}). */
        @JavascriptInterface
        public void corosCall(String id, String tool, String argsJson) {
            Coros.get(MainActivity.this).call(id, tool, argsJson);
        }

        /** Journal technique (sans jetons) pour le diagnostic. */
        @JavascriptInterface
        public String corosLog() {
            return Coros.get(MainActivity.this).log();
        }
    }
}
