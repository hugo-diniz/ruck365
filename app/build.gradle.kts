plugins {
    id("com.android.application")
}

android {
    namespace = "fr.ruck365.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "fr.ruck365.app"
        minSdk = 26          // icônes adaptatives
        targetSdk = 35
        versionCode = 11
        versionName = "2.1.1"
    }

    signingConfigs {
        // Clé stable : toutes les versions se mettent à jour par-dessus la précédente.
        // Par défaut, la clé publique du dépôt (app/ruck365-stable.jks). Pour une clé privée,
        // renseigne les secrets GitHub RUCK_KEYSTORE_B64, RUCK_KEYSTORE_PASS, RUCK_KEY_ALIAS, RUCK_KEY_PASS.
        create("stable") {
            val env = System.getenv()
            val custom = env["RUCK_KEYSTORE_FILE"]
            storeFile = file(if (!custom.isNullOrBlank()) custom else "ruck365-stable.jks")
            storePassword = env["RUCK_KEYSTORE_PASS"]?.takeIf { it.isNotBlank() } ?: "ruck365-public"
            keyAlias = env["RUCK_KEY_ALIAS"]?.takeIf { it.isNotBlank() } ?: "ruck365"
            keyPassword = env["RUCK_KEY_PASS"]?.takeIf { it.isNotBlank() } ?: "ruck365-public"
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("stable")
        }
        debug {
            signingConfig = signingConfigs.getByName("stable")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation("androidx.webkit:webkit:1.12.1")
    implementation("androidx.browser:browser:1.8.0")
}
