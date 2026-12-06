plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "fr.ruck365.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Même identifiant que la v2 : la v3 s'installe par-dessus et reprend les données.
        applicationId = "fr.ruck365.app"
        minSdk = maxOf(26, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Clé stable publique du dépôt : l'APK installé à la main se met à jour par-dessus.
        create("stable") {
            storeFile = file("ruck365-stable.jks")
            storePassword = "ruck365-public"
            keyAlias = "ruck365"
            keyPassword = "ruck365-public"
        }
        // Clé d'envoi Google Play : fournie par les secrets GitHub, jamais dans le dépôt.
        val env = System.getenv()
        val up = env["RUCK_UPLOAD_FILE"]
        if (up != null && file(up).exists()) {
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
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            val useUpload = project.hasProperty("upload") || System.getenv("RUCK_USE_UPLOAD") == "1"
            signingConfig = if (useUpload && signingConfigs.findByName("upload") != null)
                signingConfigs.getByName("upload") else signingConfigs.getByName("stable")
        }
        debug {
            signingConfig = signingConfigs.getByName("stable")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.browser:browser:1.8.0")
    // échange du classement entre téléphones proches, et lecture de QR code
    implementation("com.google.android.gms:play-services-nearby:19.5.0")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
}
