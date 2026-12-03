package fr.ruck365.app;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

/**
 * Reçoit fr.ruck365.app://oauth/coros?code=…&state=… à la fin de la connexion COROS,
 * transmet les paramètres puis ramène l'app au premier plan. Aucune interface.
 */
public class CorosCallback extends Activity {
    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Uri u = getIntent() != null ? getIntent().getData() : null;
        if (u != null) Coros.get(this).onRedirect(u);
        Intent i = new Intent(this, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        startActivity(i);
        finish();
    }
}
