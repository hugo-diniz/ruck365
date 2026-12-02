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
        versionCode = 8
        versionName = "1.6.1"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // APK perso à installer à la main : signée avec la clé de debug.
            // Remplace par ta propre clé si tu la publies un jour.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation("androidx.webkit:webkit:1.12.1")
}
