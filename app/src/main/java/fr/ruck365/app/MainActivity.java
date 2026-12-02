package fr.ruck365.app;

import android.app.Activity;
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
 *  - le rappel quotidien (sauté les jours où une séance est déjà enregistrée),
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
        root.setFitsSystemWindows(true);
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
        s.setTextZoom(100);

        final WebViewAssetLoader loader = new WebViewAssetLoader.Builder()
                .addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this))
                .build();

        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return loader.shouldInterceptRequest(request.getUrl());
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
        web.loadUrl(START_URL);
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
            w.setStatusBarColor(bg);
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

        @JavascriptInterface
        public void setReminder(boolean on, int hour, int minute, String title, String body) {
            prefs.edit()
                    .putBoolean("rem_on", on)
                    .putInt("rem_h", hour)
                    .putInt("rem_m", minute)
                    .putString("rem_title", title)
                    .putString("rem_body", body)
                    .apply();
            Reminders.schedule(MainActivity.this);
            if (on && Build.VERSION.SDK_INT >= 33
                    && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                runOnUiThread(() -> requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7));
            }
        }

        /** Date (aaaa-mm-jj) de la dernière séance : pas de rappel ce jour-là. */
        @JavascriptInterface
        public void markActive(String date) {
            prefs.edit().putString("last_active", date == null ? "" : date).apply();
        }

        @JavascriptInterface
        public void setTheme(String theme) {
            prefs.edit().putString("theme", theme).apply();
            runOnUiThread(MainActivity.this::applyBars);
        }

        /* ---- Routine pompes matin / soir ---- */

        @JavascriptInterface
        public void setRoutine(boolean on, boolean rem, int amH, int amM, int pmH, int pmM,
                               String amTitle, String pmTitle, String body) {
            prefs.edit()
                    .putBoolean("rt_on", on).putBoolean("rt_rem", rem)
                    .putInt("rt_am_h", amH).putInt("rt_am_m", amM)
                    .putInt("rt_pm_h", pmH).putInt("rt_pm_m", pmM)
                    .putString("rt_am_title", amTitle).putString("rt_pm_title", pmTitle)
                    .putString("rt_body", body)
                    .apply();
            Reminders.slot(MainActivity.this, "am");
            Reminders.slot(MainActivity.this, "pm");
            if (on && rem && Build.VERSION.SDK_INT >= 33
                    && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                runOnUiThread(() -> requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 8));
            }
        }

        /** Créneaux faits aujourd'hui (« am », « pm », « am,pm ») : pas de rappel pour eux. */
        @JavascriptInterface
        public void markRoutine(String date, String slots) {
            prefs.edit().putString("rt_done", (date == null ? "" : date) + "|" + (slots == null ? "" : slots)).apply();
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
