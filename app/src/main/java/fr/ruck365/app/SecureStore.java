package fr.ruck365.app;

import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.util.Base64;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/**
 * Valeurs chiffrées en AES-GCM avec une clé du coffre Android (Keystore) qui ne quitte jamais
 * le téléphone. Utilisé pour les jetons COROS. Les anciennes valeurs en clair sont relues
 * puis rechiffrées à la prochaine écriture.
 */
final class SecureStore implements CorosCore.Store {
    private static final String ALIAS = "ruck365_coros";
    private static final String PREFIX = "enc1:";
    private final SharedPreferences p;

    SecureStore(SharedPreferences p) {
        this.p = p;
    }

    private static SecretKey key() throws Exception {
        KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
        ks.load(null);
        if (ks.containsAlias(ALIAS)) return ((KeyStore.SecretKeyEntry) ks.getEntry(ALIAS, null)).getSecretKey();
        KeyGenerator kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
        kg.init(new KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build());
        return kg.generateKey();
    }

    @Override
    public String get(String k) {
        String v = p.getString(k, null);
        if (v == null || !v.startsWith(PREFIX)) return v;
        try {
            byte[] all = Base64.getDecoder().decode(v.substring(PREFIX.length()));
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.DECRYPT_MODE, key(), new GCMParameterSpec(128, all, 0, 12));
            return new String(c.doFinal(all, 12, all.length - 12), StandardCharsets.UTF_8);
        } catch (Exception e) {
            return null;  // clé perdue (restauration sur un autre téléphone) : reconnexion
        }
    }

    @Override
    public void put(String k, String v) {
        if (v == null) {
            p.edit().remove(k).apply();
            return;
        }
        try {
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.ENCRYPT_MODE, key());
            byte[] iv = c.getIV();
            byte[] ct = c.doFinal(v.getBytes(StandardCharsets.UTF_8));
            byte[] all = new byte[iv.length + ct.length];
            System.arraycopy(iv, 0, all, 0, iv.length);
            System.arraycopy(ct, 0, all, iv.length, ct.length);
            p.edit().putString(k, PREFIX + Base64.getEncoder().encodeToString(all)).apply();
        } catch (Exception e) {
            p.edit().putString(k, v).apply();  // coffre indisponible : repli en préférences privées
        }
    }

    @Override
    public void clear() {
        p.edit().clear().apply();
    }
}
