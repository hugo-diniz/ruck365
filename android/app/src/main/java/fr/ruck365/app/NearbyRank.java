package fr.ruck365.app;

import android.Manifest;
import android.app.Activity;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;

import androidx.annotation.NonNull;

import com.google.android.gms.nearby.Nearby;
import com.google.android.gms.nearby.connection.AdvertisingOptions;
import com.google.android.gms.nearby.connection.ConnectionInfo;
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback;
import com.google.android.gms.nearby.connection.ConnectionResolution;
import com.google.android.gms.nearby.connection.ConnectionsClient;
import com.google.android.gms.nearby.connection.ConnectionsStatusCodes;
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo;
import com.google.android.gms.nearby.connection.DiscoveryOptions;
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback;
import com.google.android.gms.nearby.connection.Payload;
import com.google.android.gms.nearby.connection.PayloadCallback;
import com.google.android.gms.nearby.connection.PayloadTransferUpdate;
import com.google.android.gms.nearby.connection.Strategy;

import org.json.JSONObject;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Échange des points du classement entre téléphones proches (Nearby Connections :
 * Bluetooth, BLE et Wi-Fi, sans appairage ni internet). Les deux téléphones annoncent
 * et cherchent en même temps ; une fois connectés, chacun envoie son code de classement,
 * puis la connexion est coupée quand les deux codes sont passés.
 */
final class NearbyRank {
    interface Sink { void send(String event, Object arg); }

    static final int PERM_CODE = 9, BT_CODE = 10;
    private static final String SERVICE = "fr.ruck365.rank";

    private final Activity act;
    private final Sink out;
    private ConnectionsClient client;
    private String myName = "Ruck 365", myCode = "";
    private boolean wanted;

    private final Set<String> outgoing = new HashSet<>();
    private final Set<String> connected = new HashSet<>();
    private final Map<String, String> names = new HashMap<>();
    private final Map<String, Long> sentPayload = new HashMap<>();
    private final Set<String> sentDone = new HashSet<>();
    private final Set<String> gotData = new HashSet<>();

    NearbyRank(Activity act, Sink out) {
        this.act = act;
        this.out = out;
    }

    /* ---------- autorisations et Bluetooth ---------- */

    private String[] perms() {
        List<String> p = new ArrayList<>();
        if (Build.VERSION.SDK_INT >= 31) {
            p.add(Manifest.permission.BLUETOOTH_SCAN);
            p.add(Manifest.permission.BLUETOOTH_ADVERTISE);
            p.add(Manifest.permission.BLUETOOTH_CONNECT);
        }
        if (Build.VERSION.SDK_INT >= 33) p.add(Manifest.permission.NEARBY_WIFI_DEVICES);
        else p.add(Manifest.permission.ACCESS_FINE_LOCATION);
        return p.toArray(new String[0]);
    }

    private boolean hasPerms() {
        for (String p : perms()) if (act.checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) return false;
        return true;
    }

    private boolean btOn() {
        try {
            BluetoothManager bm = (BluetoothManager) act.getSystemService(Context.BLUETOOTH_SERVICE);
            BluetoothAdapter a = bm == null ? null : bm.getAdapter();
            return a != null && a.isEnabled();
        } catch (Exception e) {
            return false;
        }
    }

    private boolean hasBt() {
        try {
            BluetoothManager bm = (BluetoothManager) act.getSystemService(Context.BLUETOOTH_SERVICE);
            return bm != null && bm.getAdapter() != null;
        } catch (Exception e) {
            return false;
        }
    }

    /** Demande à Android d'allumer le Bluetooth (Nearby ne le fait plus lui-même). */
    void askBluetooth() {
        try {
            act.startActivityForResult(new Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), BT_CODE);
        } catch (Exception e) {
            try {
                act.startActivity(new Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS));
            } catch (Exception ignored) {}
        }
    }

    void onPermResult(int[] res) {
        boolean ok = res.length > 0;
        for (int r : res) ok &= r == PackageManager.PERMISSION_GRANTED;
        if (ok) begin();
        else state("denied", null);
    }

    void onBtResult() {
        if (wanted) begin();
    }

    /* ---------- démarrage / arrêt ---------- */

    void start(String name, String code) {
        myName = name == null || name.isEmpty() ? "Ruck 365" : (name.length() > 24 ? name.substring(0, 24) : name);
        myCode = code == null ? "" : code;
        wanted = true;
        begin();
    }

    /** Met à jour le code envoyé (les points ont pu changer depuis l'ouverture). */
    void setCode(String code) {
        if (code != null) myCode = code;
    }

    private void begin() {
        if (!wanted) return;
        if (!hasBt()) {
            state("nobt", null);
            return;
        }
        if (!hasPerms()) {
            act.requestPermissions(perms(), PERM_CODE);
            return;
        }
        if (!btOn()) {
            state("btoff", null);
            return;
        }
        if (client == null) client = Nearby.getConnectionsClient(act);
        client.stopAdvertising();
        client.stopDiscovery();
        AdvertisingOptions ao = new AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build();
        client.startAdvertising(myName, SERVICE, life, ao)
                .addOnFailureListener(e -> state("error", "annonce : " + e.getMessage()));
        DiscoveryOptions dop = new DiscoveryOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build();
        client.startDiscovery(SERVICE, discovery, dop)
                .addOnSuccessListener(v -> state("searching", null))
                .addOnFailureListener(e -> state("error", "recherche : " + e.getMessage()));
    }

    void stop() {
        wanted = false;
        if (client != null) {
            try {
                client.stopAdvertising();
                client.stopDiscovery();
                client.stopAllEndpoints();
            } catch (Exception ignored) {}
        }
        outgoing.clear();
        connected.clear();
        names.clear();
        sentPayload.clear();
        sentDone.clear();
        gotData.clear();
    }

    /* ---------- échange ---------- */

    /** Demande d'échange vers un téléphone trouvé. */
    void request(String eid) {
        if (client == null) return;
        if (connected.contains(eid)) {
            sendCode(eid);
            return;
        }
        outgoing.add(eid);
        peer("asking", eid, null);
        client.requestConnection(myName, eid, life)
                .addOnFailureListener(e -> {
                    outgoing.remove(eid);
                    int code = e instanceof com.google.android.gms.common.api.ApiException
                            ? ((com.google.android.gms.common.api.ApiException) e).getStatusCode() : -1;
                    if (code == ConnectionsStatusCodes.STATUS_ALREADY_CONNECTED_TO_ENDPOINT) {
                        connected.add(eid);
                        sendCode(eid);
                    } else {
                        peer("failed", eid, e.getMessage());
                    }
                });
    }

    /** Réponse de l'utilisateur à une demande reçue. */
    void answer(String eid, boolean yes) {
        if (client == null) return;
        if (yes) client.acceptConnection(eid, payloads);
        else client.rejectConnection(eid);
    }

    private void sendCode(String eid) {
        if (client == null || myCode.isEmpty()) return;
        Payload p = Payload.fromBytes(myCode.getBytes(StandardCharsets.UTF_8));
        sentPayload.put(eid, p.getId());
        client.sendPayload(eid, p);
        peer("sending", eid, null);
    }

    private void maybeDone(String eid) {
        if (sentDone.contains(eid) && gotData.contains(eid)) {
            peer("done", eid, null);
            // petite marge pour que l'autre téléphone finisse de lire
            new android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(() -> {
                if (client != null) client.disconnectFromEndpoint(eid);
                connected.remove(eid);
                sentDone.remove(eid);
                gotData.remove(eid);
            }, 1500);
        }
    }

    private final EndpointDiscoveryCallback discovery = new EndpointDiscoveryCallback() {
        @Override
        public void onEndpointFound(@NonNull String eid, @NonNull DiscoveredEndpointInfo info) {
            if (!SERVICE.equals(info.getServiceId())) return;
            names.put(eid, info.getEndpointName());
            peer("found", eid, null);
        }

        @Override
        public void onEndpointLost(@NonNull String eid) {
            peer("lost", eid, null);
        }
    };

    private final ConnectionLifecycleCallback life = new ConnectionLifecycleCallback() {
        @Override
        public void onConnectionInitiated(@NonNull String eid, @NonNull ConnectionInfo info) {
            names.put(eid, info.getEndpointName());
            if (outgoing.contains(eid)) {
                // c'est nous qui avons demandé : on accepte de notre côté
                client.acceptConnection(eid, payloads);
            } else {
                // l'utilisateur doit accepter (code à 4 chiffres affiché des deux côtés)
                peer("ask", eid, info.getAuthenticationDigits());
            }
        }

        @Override
        public void onConnectionResult(@NonNull String eid, @NonNull ConnectionResolution r) {
            outgoing.remove(eid);
            int st = r.getStatus().getStatusCode();
            if (st == ConnectionsStatusCodes.STATUS_OK) {
                connected.add(eid);
                sendCode(eid);
            } else if (st == ConnectionsStatusCodes.STATUS_CONNECTION_REJECTED) {
                peer("rejected", eid, null);
            } else {
                peer("failed", eid, r.getStatus().getStatusMessage());
            }
        }

        @Override
        public void onDisconnected(@NonNull String eid) {
            connected.remove(eid);
            peer("idle", eid, null);
        }
    };

    private final PayloadCallback payloads = new PayloadCallback() {
        @Override
        public void onPayloadReceived(@NonNull String eid, @NonNull Payload p) {
            if (p.getType() != Payload.Type.BYTES || p.asBytes() == null) return;
            String txt = new String(p.asBytes(), StandardCharsets.UTF_8);
            gotData.add(eid);
            try {
                JSONObject o = new JSONObject();
                o.put("eid", eid);
                o.put("name", names.containsKey(eid) ? names.get(eid) : "");
                o.put("code", txt);
                out.send("nbData", o.toString());
            } catch (Exception ignored) {}
            maybeDone(eid);
        }

        @Override
        public void onPayloadTransferUpdate(@NonNull String eid, @NonNull PayloadTransferUpdate u) {
            Long id = sentPayload.get(eid);
            if (id == null || u.getPayloadId() != id) return;
            if (u.getStatus() == PayloadTransferUpdate.Status.SUCCESS) {
                sentDone.add(eid);
                maybeDone(eid);
            } else if (u.getStatus() == PayloadTransferUpdate.Status.FAILURE) {
                peer("failed", eid, "envoi");
            }
        }
    };

    /* ---------- vers Dart ---------- */

    private void state(String s, String msg) {
        try {
            JSONObject o = new JSONObject();
            o.put("s", s);
            if (msg != null) o.put("msg", msg);
            out.send("nbState", o.toString());
        } catch (Exception ignored) {}
    }

    private void peer(String s, String eid, String extra) {
        try {
            JSONObject o = new JSONObject();
            o.put("s", s);
            o.put("eid", eid);
            o.put("name", names.containsKey(eid) ? names.get(eid) : "");
            if (extra != null) o.put("x", extra);
            out.send("nbPeer", o.toString());
        } catch (Exception ignored) {}
    }
}
