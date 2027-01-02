import java.util.Properties
import java.io.FileInputStream

// Signing rilis dibaca dari android/key.properties (di-git-ignore; repo ini publik).
// Bila berkasnya tidak ada (mis. di mesin lain / CI), build jatuh ke debug signing.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.envieo.ess"
    // Diminta flutter_local_notifications 23 dan androidx.core 1.19; bawaan Flutter 3.50 masih 36.
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Dibutuhkan oleh flutter_local_notifications
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.envieo.ess"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Label bawaan bila build tanpa flavor (mis. flutter test).
        manifestPlaceholders["appLabel"] = "Anvieo ESS"
    }

    // Satu codebase, banyak "edisi": umum (aplikasi publik Anvieo ESS) dan
    // whitelabel per perusahaan. Flavor hanya mengatur applicationId, label,
    // dan ikon home screen; API key + mode login diinjeksikan via --dart-define
    // (lihat lib/core/config/flavor_config.dart dan .env.<edisi>.json).
    flavorDimensions += "edition"
    productFlavors {
        create("umum") {
            dimension = "edition"
            // applicationId tetap com.envieo.ess (default).
            manifestPlaceholders["appLabel"] = "Anvieo ESS"
        }
        create("kopel") {
            dimension = "edition"
            applicationId = "id.co.kbmsolutions.presensi.rendyv2"
            manifestPlaceholders["appLabel"] = "Presensi KBM"
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
