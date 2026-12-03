package fr.ruck365.app;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URI;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.Map;

/**
 * Client du serveur MCP officiel de COROS (https://mcp.coros.com/mcp), sans dépendance Android :
 *  - découverte OAuth (RFC 9728 puis RFC 8414),
 *  - enregistrement dynamique du client (RFC 7591), client public sans secret,
 *  - code d'autorisation + PKCE S256 (RFC 7636), indicateur de ressource (RFC 8707),
 *  - rafraîchissement du jeton,
 *  - appels MCP en JSON-RPC sur « Streamable HTTP » (réponse JSON ou flux SSE).
 *
 * Les jetons ne quittent jamais cette classe : le JavaScript de l'app n'y a pas accès.
 */
public class CorosCore {

    /** Stockage clé/valeur (SharedPreferences sur Android, une Map en test). */
    public interface Store {
        String get(String k);
        void put(String k, String v);
        void clear();
    }

    public static final String SCOPE = "openid mcp.tools offline_access";
    public static final String PROTOCOL = "2025-06-18";

    public static String regionUrl(String region) {
        if ("eu".equals(region)) return "https://mcpeu.coros.com/mcp";
        if ("us".equals(region)) return "https://mcpus.coros.com/mcp";
        if ("cn".equals(region)) return "https://mcpcn.coros.com/mcp";
        return "https://mcp.coros.com/mcp";
    }

    private final Store st;
    private final String appVersion;
    private final SecureRandom rnd = new SecureRandom();
    private final StringBuilder log = new StringBuilder();
    private int rpcId = 1;

    public CorosCore(Store store, String appVersion) {
        this.st = store;
        this.appVersion = appVersion;
    }

    public boolean connected() {
        return st.get("refresh") != null || st.get("access") != null;
    }

    public synchronized String log() {
        return log.toString();
    }

    private synchronized void note(String s) {
        log.append(s).append('\n');
        if (log.length() > 20000) log.delete(0, log.length() - 20000);
    }

    /* ------------------------------------------------------------------ OAuth */

    /**
     * Prépare l'autorisation et renvoie l'URL à ouvrir dans le navigateur.
     * @param redirect URI de retour (schéma privé de l'app, ou boucle locale 127.0.0.1)
     */
    public String beginAuth(String mcpUrl, String redirect) throws Exception {
        JSONObject as = discover(mcpUrl);
        String issuer = as.optString("issuer", "");
        String clientKey = "client:" + issuer + "|" + redirect;
        String clientId = st.get(clientKey);
        if (clientId == null) {
            clientId = register(as, redirect);
            st.put(clientKey, clientId);
        }
        String verifier = b64(randomBytes(48));
        String challenge = b64(MessageDigest.getInstance("SHA-256")
                .digest(verifier.getBytes(StandardCharsets.US_ASCII)));
        String state = b64(randomBytes(18));

        st.put("p_verifier", verifier);
        st.put("p_state", state);
        st.put("p_redirect", redirect);
        st.put("p_client", clientId);
        st.put("p_token_ep", as.getString("token_endpoint"));
        st.put("p_mcp", mcpUrl);

        String url = as.getString("authorization_endpoint")
                + (as.getString("authorization_endpoint").contains("?") ? "&" : "?")
                + "response_type=code"
                + "&client_id=" + enc(clientId)
                + "&redirect_uri=" + enc(redirect)
                + "&scope=" + enc(SCOPE)
                + "&state=" + enc(state)
                + "&code_challenge=" + enc(challenge)
                + "&code_challenge_method=S256"
                + "&resource=" + enc(mcpUrl);
        note("auth: ouverture de " + as.getString("authorization_endpoint"));
        return url;
    }

    /** Termine l'autorisation à partir des paramètres reçus sur l'URI de retour. */
    public void finishAuth(Map<String, String> q) throws Exception {
        if (q.get("error") != null) {
            throw new IOException("COROS a refusé : " + q.get("error")
                    + (q.get("error_description") != null ? " (" + q.get("error_description") + ")" : ""));
        }
        String state = st.get("p_state");
        if (state == null || !state.equals(q.get("state"))) throw new IOException("état OAuth invalide");
        String code = q.get("code");
        if (code == null) throw new IOException("code manquant");
        String body = "grant_type=authorization_code"
                + "&code=" + enc(code)
                + "&redirect_uri=" + enc(st.get("p_redirect"))
                + "&client_id=" + enc(st.get("p_client"))
                + "&code_verifier=" + enc(st.get("p_verifier"))
                + "&resource=" + enc(st.get("p_mcp"));
        Http r = http("POST", st.get("p_token_ep"), "application/x-www-form-urlencoded", body, null, null);
        if (r.code / 100 != 2) throw new IOException("jeton refusé (" + r.code + ") " + cut(r.body));
        saveTokens(new JSONObject(r.body));
        st.put("client", st.get("p_client"));
        st.put("token_ep", st.get("p_token_ep"));
        st.put("mcp", st.get("p_mcp"));
        st.put("since", String.valueOf(System.currentTimeMillis()));
        for (String k : new String[]{"p_verifier", "p_state", "p_redirect", "p_client", "p_token_ep", "p_mcp"}) st.put(k, null);
        st.put("session", null);
        note("auth: connecté");
    }

    public void disconnect() {
        // jetons, session et identifiant client : tout est effacé
        st.clear();
        note("déconnecté");
    }

    public String mcpUrl() {
        return st.get("mcp");
    }

    private JSONObject discover(String mcpUrl) throws Exception {
        URI u = URI.create(mcpUrl);
        String origin = u.getScheme() + "://" + u.getAuthority();
        String asUrl = null;
        // 1) métadonnées de la ressource protégée (RFC 9728)
        for (String p : new String[]{origin + "/.well-known/oauth-protected-resource" + u.getPath(),
                origin + "/.well-known/oauth-protected-resource"}) {
            try {
                Http r = http("GET", p, null, null, null, null);
                if (r.code == 200) {
                    JSONArray a = new JSONObject(r.body).optJSONArray("authorization_servers");
                    if (a != null && a.length() > 0) { asUrl = a.optString(0); break; }
                }
            } catch (IOException | JSONException ignored) { }
        }
        // 2) métadonnées du serveur d'autorisation (RFC 8414, puis OpenID)
        String base = asUrl != null ? asUrl.replaceAll("/+$", "") : origin;
        URI b = URI.create(base);
        String bo = b.getScheme() + "://" + b.getAuthority();
        String bp = b.getPath() == null ? "" : b.getPath();
        for (String p : new String[]{bo + "/.well-known/oauth-authorization-server" + bp,
                bo + "/.well-known/openid-configuration" + bp,
                base + "/.well-known/openid-configuration"}) {
            try {
                Http r = http("GET", p, null, null, null, null);
                if (r.code == 200) {
                    JSONObject j = new JSONObject(r.body);
                    if (j.has("authorization_endpoint") && j.has("token_endpoint")) {
                        note("découverte: " + p);
                        return j;
                    }
                }
            } catch (IOException | JSONException ignored) { }
        }
        throw new IOException("serveur d'autorisation COROS introuvable");
    }

    private String register(JSONObject as, String redirect) throws Exception {
        String ep = as.optString("registration_endpoint", "");
        if (ep.isEmpty()) throw new IOException("COROS n'accepte pas l'enregistrement automatique d'app");
        JSONObject req = new JSONObject();
        req.put("client_name", "Ruck 365");
        req.put("redirect_uris", new JSONArray().put(redirect));
        req.put("grant_types", new JSONArray().put("authorization_code").put("refresh_token"));
        req.put("response_types", new JSONArray().put("code"));
        req.put("token_endpoint_auth_method", "none");
        req.put("application_type", "native");
        req.put("scope", SCOPE);
        Http r = http("POST", ep, "application/json", req.toString(), null, null);
        if (r.code / 100 != 2) throw new IOException("enregistrement refusé (" + r.code + ") " + cut(r.body));
        String id = new JSONObject(r.body).optString("client_id", "");
        if (id.isEmpty()) throw new IOException("pas de client_id");
        note("enregistrement: client " + id.substring(0, Math.min(6, id.length())) + "…");
        return id;
    }

    private void saveTokens(JSONObject t) throws JSONException {
        st.put("access", t.getString("access_token"));
        String rt = t.optString("refresh_token", "");
        if (!rt.isEmpty()) st.put("refresh", rt);
        long exp = t.optLong("expires_in", 3600);
        st.put("exp", String.valueOf(System.currentTimeMillis() + (exp - 60) * 1000L));
    }

    private boolean refresh() throws Exception {
        String rt = st.get("refresh");
        if (rt == null) return false;
        String body = "grant_type=refresh_token&refresh_token=" + enc(rt)
                + "&client_id=" + enc(st.get("client"))
                + "&resource=" + enc(st.get("mcp"));
        Http r = http("POST", st.get("token_ep"), "application/x-www-form-urlencoded", body, null, null);
        if (r.code / 100 != 2) {
            note("rafraîchissement refusé (" + r.code + ")");
            if (r.code == 400 || r.code == 401) { st.put("access", null); st.put("refresh", null); }
            return false;
        }
        saveTokens(new JSONObject(r.body));
        note("jeton rafraîchi");
        return true;
    }

    private String token() throws Exception {
        String a = st.get("access");
        String exp = st.get("exp");
        if (a == null || exp == null || System.currentTimeMillis() > Long.parseLong(exp)) {
            if (!refresh()) throw new AuthException();
            a = st.get("access");
        }
        return a;
    }

    public static class AuthException extends IOException {
        AuthException() { super("reconnexion à COROS nécessaire"); }
    }

    /* ------------------------------------------------------------------ MCP */

    /** Appelle un outil MCP et renvoie l'objet « result » JSON-RPC (texte JSON). */
    public synchronized String callTool(String name, JSONObject args) throws Exception {
        JSONObject params = new JSONObject();
        params.put("name", name);
        params.put("arguments", args == null ? new JSONObject() : args);
        return rpc("tools/call", params, true).toString();
    }

    public synchronized String listTools() throws Exception {
        return rpc("tools/list", new JSONObject(), true).toString();
    }

    private JSONObject rpc(String method, JSONObject params, boolean retry) throws Exception {
        if (st.get("session") == null && !"initialize".equals(method)) initialize();
        JSONObject req = new JSONObject();
        req.put("jsonrpc", "2.0");
        int id = rpcId++;
        req.put("id", id);
        req.put("method", method);
        req.put("params", params);
        Http r = post(req);
        if (r.code == 401 && retry) {
            st.put("exp", "0");
            return rpc(method, params, false);
        }
        if ((r.code == 404 || r.code == 400) && retry && st.get("session") != null) {
            st.put("session", null);  // session expirée côté serveur
            return rpc(method, params, false);
        }
        if (r.code / 100 != 2) throw new IOException("MCP " + method + " : HTTP " + r.code + " " + cut(r.body));
        JSONObject res = pick(r, id);
        if (res.has("error")) {
            JSONObject e = res.optJSONObject("error");
            throw new IOException("MCP " + method + " : " + (e != null ? e.optString("message", e.toString()) : "erreur"));
        }
        JSONObject out = res.optJSONObject("result");
        if (out == null) throw new IOException("MCP " + method + " : réponse vide");
        note(method + (params.has("name") ? " " + params.optString("name") : "") + " : ok, " + r.body.length() + " o");
        return out;
    }

    private void initialize() throws Exception {
        JSONObject p = new JSONObject();
        p.put("protocolVersion", PROTOCOL);
        p.put("capabilities", new JSONObject());
        JSONObject ci = new JSONObject();
        ci.put("name", "Ruck 365");
        ci.put("version", appVersion);
        p.put("clientInfo", ci);
        JSONObject req = new JSONObject();
        req.put("jsonrpc", "2.0");
        int id = rpcId++;
        req.put("id", id);
        req.put("method", "initialize");
        req.put("params", p);
        st.put("session", null);
        Http r = post(req);
        if (r.code == 401) {
            st.put("exp", "0");
            r = post(req);
        }
        if (r.code / 100 != 2) throw new IOException("MCP initialize : HTTP " + r.code + " " + cut(r.body));
        JSONObject res = pick(r, id);
        if (res.has("error")) throw new IOException("MCP initialize : " + res.optJSONObject("error"));
        String sid = r.session;
        st.put("session", sid == null ? "-" : sid);
        JSONObject ver = res.optJSONObject("result");
        if (ver != null && ver.has("protocolVersion")) st.put("proto", ver.optString("protocolVersion"));
        JSONObject n = new JSONObject();
        n.put("jsonrpc", "2.0");
        n.put("method", "notifications/initialized");
        post(n);
        note("MCP initialisé" + (sid != null ? " (session)" : ""));
    }

    private Http post(JSONObject body) throws Exception {
        String sid = st.get("session");
        if ("-".equals(sid)) sid = null;
        String proto = st.get("proto");
        return http("POST", st.get("mcp"), "application/json", body.toString(), token(), new String[]{
                "Accept", "application/json, text/event-stream",
                "Mcp-Session-Id", sid,
                "MCP-Protocol-Version", proto == null ? PROTOCOL : proto});
    }

    /** Extrait la réponse JSON-RPC d'id donné, que le corps soit du JSON ou un flux SSE. */
    static JSONObject pick(Http r, int id) throws Exception {
        String ct = r.type == null ? "" : r.type.toLowerCase();
        if (!ct.contains("event-stream")) {
            String b = r.body.trim();
            if (b.startsWith("[")) {
                JSONArray a = new JSONArray(b);
                for (int i = 0; i < a.length(); i++) {
                    JSONObject o = a.optJSONObject(i);
                    if (o != null && o.optInt("id", -1) == id) return o;
                }
                throw new IOException("réponse sans id " + id);
            }
            return new JSONObject(b);
        }
        StringBuilder data = new StringBuilder();
        for (String line : (r.body + "\n\n").split("\r?\n", -1)) {
            if (line.startsWith("data:")) {
                if (data.length() > 0) data.append('\n');
                data.append(line.substring(5).startsWith(" ") ? line.substring(6) : line.substring(5));
            } else if (line.isEmpty() && data.length() > 0) {
                try {
                    JSONObject o = new JSONObject(data.toString());
                    if (o.optInt("id", -1) == id && (o.has("result") || o.has("error"))) return o;
                } catch (JSONException ignored) { }
                data.setLength(0);
            }
        }
        throw new IOException("flux SSE sans réponse " + id);
    }

    /* ------------------------------------------------------------------ HTTP */

    static class Http {
        int code;
        String body = "";
        String type;
        String session;
    }

    private Http http(String method, String url, String ctype, String body, String bearer, String[] headers) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(60000);
        c.setRequestMethod(method);
        c.setInstanceFollowRedirects(true);
        c.setRequestProperty("User-Agent", "Ruck365/" + appVersion);
        if (!"POST".equals(method) || headers == null) c.setRequestProperty("Accept", "application/json");
        if (bearer != null) c.setRequestProperty("Authorization", "Bearer " + bearer);
        if (headers != null) {
            for (int i = 0; i + 1 < headers.length; i += 2) {
                if (headers[i + 1] != null) c.setRequestProperty(headers[i], headers[i + 1]);
            }
        }
        if (body != null) {
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", ctype);
            byte[] b = body.getBytes(StandardCharsets.UTF_8);
            c.setFixedLengthStreamingMode(b.length);
            try (OutputStream o = c.getOutputStream()) { o.write(b); }
        }
        Http r = new Http();
        r.code = c.getResponseCode();
        r.type = c.getContentType();
        r.session = c.getHeaderField("Mcp-Session-Id");
        InputStream in = r.code >= 400 ? c.getErrorStream() : c.getInputStream();
        if (in != null) {
            try (InputStream i = in) {
                ByteArrayOutputStream bo = new ByteArrayOutputStream();
                byte[] buf = new byte[8192];
                int n;
                while ((n = i.read(buf)) > 0) bo.write(buf, 0, n);
                r.body = new String(bo.toByteArray(), StandardCharsets.UTF_8);
            }
        }
        c.disconnect();
        if (r.code >= 400) note(method + " " + url.replaceAll("\\?.*", "") + " → " + r.code);
        return r;
    }

    private byte[] randomBytes(int n) {
        byte[] b = new byte[n];
        rnd.nextBytes(b);
        return b;
    }

    static String b64(byte[] b) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(b);
    }

    static String enc(String s) {
        try {
            return URLEncoder.encode(s == null ? "" : s, "UTF-8").replace("+", "%20");
        } catch (Exception e) {
            return "";
        }
    }

    static String cut(String s) {
        if (s == null) return "";
        s = s.replaceAll("\\s+", " ");
        return s.length() > 200 ? s.substring(0, 200) + "…" : s;
    }
}
