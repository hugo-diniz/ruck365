package fr.ruck365.app;

import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;

import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Côté Android de la liaison COROS : stockage privé des jetons, ouverture du navigateur,
 * réception du retour OAuth et file d'appels en arrière-plan.
 * Les événements partent vers le JavaScript sous forme JSON via {@link Listener}.
 */
public final class Coros {

    /** Retour OAuth par schéma privé (déclaré dans le manifeste sur CorosCallback). */
    public static final String REDIRECT = "fr.ruck365.app://oauth/coros";
    /** Repli si COROS refuse le schéma privé : boucle locale (RFC 8252 §7.3). */
    static final int LOOP_PORT = 47365;
    static final String LOOP_REDIRECT = "http://127.0.0.1:" + LOOP_PORT + "/coros";

    public interface Listener {
        void event(String json);
    }

    private static Coros inst;

    public static synchronized Coros get(Context c) {
        if (inst == null) inst = new Coros(c.getApplicationContext());
        return inst;
    }

    private final Context app;
    private final CorosCore core;
    private final ExecutorService ex = Executors.newSingleThreadExecutor();
    private volatile Listener listener;
    private volatile ServerSocket loop;

    private Coros(Context c) {
        app = c;
        final SharedPreferences p = c.getSharedPreferences("coros", Context.MODE_PRIVATE);
        String ver = "1.1";
        try {
            ver = c.getPackageManager().getPackageInfo(c.getPackageName(), 0).versionName;
        } catch (Exception ignored) { }
        core = new CorosCore(new SecureStore(p), ver);
    }

    /** Événements arrivés sans interface (retour OAuth pendant que l'app était fermée). */
    private final java.util.ArrayList<String> queue = new java.util.ArrayList<>();

    public void setListener(Listener l) {
        listener = l;
        if (l == null) return;
        java.util.ArrayList<String> q;
        synchronized (queue) { q = new java.util.ArrayList<>(queue); queue.clear(); }
        for (String e : q) l.event(e);
    }

    private void send(String json) {
        Listener l = listener;
        if (l != null) { l.event(json); return; }
        synchronized (queue) { if (queue.size() < 20) queue.add(json); }
    }

    private void emit(String type, String key, String val) {
        try {
            JSONObject o = new JSONObject();
            o.put("type", type);
            if (key != null) o.put(key, val);
            send(o.toString());
        } catch (Exception ignored) { }
    }

    public String state() {
        try {
            JSONObject o = new JSONObject();
            o.put("connected", core.connected());
            String u = core.mcpUrl();
            o.put("server", u == null ? "" : u);
            return o.toString();
        } catch (Exception e) {
            return "{}";
        }
    }

    public String log() {
        return core.log();
    }

    /** Lance la connexion : découverte, enregistrement, puis ouverture du navigateur. */
    public void connect(final String region) {
        ex.execute(() -> {
            String mcp = CorosCore.regionUrl(region);
            String url;
            try {
                url = core.beginAuth(mcp, REDIRECT);
            } catch (Exception first) {
                // schéma privé refusé à l'enregistrement : on tente la boucle locale
                try {
                    url = core.beginAuth(mcp, LOOP_REDIRECT);
                    listenLoopback();
                } catch (Exception e) {
                    emit("error", "message", first.getMessage() + " / " + e.getMessage());
                    return;
                }
            }
            try {
                openAuth(url);
                emit("opened", null, null);
            } catch (Exception e) {
                emit("error", "message", "aucun navigateur : " + e.getMessage());
            }
        });
    }

    /** Onglet de navigateur intégré (Custom Tab) si possible, sinon le navigateur. */
    private void openAuth(String url) {
        Uri u = Uri.parse(url);
        try {
            androidx.browser.customtabs.CustomTabsIntent ct = new androidx.browser.customtabs.CustomTabsIntent.Builder()
                    .setShowTitle(true).build();
            ct.intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            ct.launchUrl(app, u);
        } catch (Exception e) {
            Intent i = new Intent(Intent.ACTION_VIEW, u);
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            app.startActivity(i);
        }
    }

    CorosCore core() {
        return core;
    }

    /** Appelé par CorosCallback (schéma privé). */
    public void onRedirect(Uri u) {
        final Map<String, String> q = new HashMap<>();
        for (String k : u.getQueryParameterNames()) q.put(k, u.getQueryParameter(k));
        finish(q);
    }

    private void finish(final Map<String, String> q) {
        ex.execute(() -> {
            try {
                core.finishAuth(q);
                emit("connected", null, null);
            } catch (Exception e) {
                emit("error", "message", e.getMessage());
            }
        });
    }

    public void disconnect() {
        ex.execute(() -> {
            core.disconnect();
            emit("disconnected", null, null);
        });
    }

    /** Appel d'outil MCP : le résultat revient par l'événement « result » avec le même id. */
    public void call(final String id, final String tool, final String argsJson) {
        ex.execute(() -> {
            try {
                JSONObject args = argsJson == null || argsJson.isEmpty() ? new JSONObject() : new JSONObject(argsJson);
                String res = "tools/list".equals(tool) ? core.listTools() : core.callTool(tool, args);
                JSONObject o = new JSONObject();
                o.put("type", "result");
                o.put("id", id);
                o.put("result", new JSONObject(res));
                send(o.toString());
            } catch (Exception e) {
                try {
                    JSONObject o = new JSONObject();
                    o.put("type", "result");
                    o.put("id", id);
                    o.put("error", String.valueOf(e.getMessage()));
                    o.put("auth", e instanceof CorosCore.AuthException);
                    send(o.toString());
                } catch (Exception ignored) { }
            }
        });
    }

    /** Petit serveur local à usage unique, fermé après 10 minutes. */
    private void listenLoopback() throws Exception {
        if (loop != null) try { loop.close(); } catch (Exception ignored) { }
        final ServerSocket ss = new ServerSocket(LOOP_PORT, 1, InetAddress.getByName("127.0.0.1"));
        ss.setSoTimeout(10 * 60 * 1000);
        loop = ss;
        new Thread(() -> {
            try (Socket s = ss.accept()) {
                BufferedReader r = new BufferedReader(new InputStreamReader(s.getInputStream(), StandardCharsets.UTF_8));
                String line = r.readLine();  // GET /coros?code=…&state=… HTTP/1.1
                String html = "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'>"
                        + "<body style='font-family:sans-serif;padding:32px;text-align:center'>"
                        + "<h2>COROS</h2><p>C'est fait. Retourne dans Ruck 365.</p></body>";
                byte[] b = html.getBytes(StandardCharsets.UTF_8);
                OutputStream o = s.getOutputStream();
                o.write(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: "
                        + b.length + "\r\nConnection: close\r\n\r\n").getBytes(StandardCharsets.US_ASCII));
                o.write(b);
                o.flush();
                if (line != null && line.startsWith("GET ")) {
                    String path = line.split(" ")[1];
                    finish(parseQuery(path.contains("?") ? path.substring(path.indexOf('?') + 1) : ""));
                    Intent i = new Intent(app, MainActivity.class);
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
                    app.startActivity(i);
                }
            } catch (Exception ignored) {
            } finally {
                try { ss.close(); } catch (Exception ignored) { }
            }
        }, "coros-loop").start();
    }

    static Map<String, String> parseQuery(String q) {
        Map<String, String> m = new HashMap<>();
        for (String kv : q.split("&")) {
            if (kv.isEmpty()) continue;
            int e = kv.indexOf('=');
            try {
                String k = java.net.URLDecoder.decode(e < 0 ? kv : kv.substring(0, e), "UTF-8");
                String v = e < 0 ? "" : java.net.URLDecoder.decode(kv.substring(e + 1), "UTF-8");
                m.put(k, v);
            } catch (Exception ignored) { }
        }
        return m;
    }
}
