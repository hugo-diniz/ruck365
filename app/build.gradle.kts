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
        // Clé stable publique du dépôt : l'APK installé à la main se met à jour par-dessus.
        create("stable") {
            storeFile = file("ruck365-stable.jks")
            storePassword = "ruck365-public"
            keyAlias = "ruck365"
            keyPassword = "ruck365-public"
        }
        // Clé d'envoi Google Play (privée) : uniquement depuis les secrets GitHub, jamais dans le dépôt.
        val env = System.getenv()
        val up = env["RUCK_UPLOAD_FILE"]
        if (!up.isNullOrBlank()) {
            create("upload") {
                storeFile = file(up)
                storePassword = env["RUCK_UPLOAD_STORE_PASS"]
                keyAlias = env["RUCK_UPLOAD_KEY_ALIAS"]
                keyPassword = env["RUCK_UPLOAD_KEY_PASS"] ?: env["RUCK_UPLOAD_STORE_PASS"]
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = if (project.hasProperty("upload") && signingConfigs.findByName("upload") != null)
                signingConfigs.getByName("upload") else signingConfigs.getByName("stable")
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
