import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cloud.atomi.alcohol_neon"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (desugars java.time APIs).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // LPSM application id (cloud.durian.<landscape>.<platform>.<service>) — identical
        // to the iOS bundle id. Once flavors are declared Android always requires
        // --flavor, so this base id is never shipped; it maps to the local `lapras`
        // landscape purely for consistency with iOS's flavorless configs, and each
        // flavor overrides it with its own landscape below.
        applicationId = "cloud.durian.lapras.alcohol.neon.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // The friend quest widget is on only in pichu: prod zinc has no quests yet.
        manifestPlaceholders["questWidget"] = "false"
    }

    // Per-landscape flavors (bundle-id-as-marker): each sets its full LPSM
    // applicationId (cloud.durian.<landscape>.alcohol.neon.app — identical to iOS) + app
    // name — including prod (raichu), so all three install side-by-side and prod has
    // a distinct id. The Logto redirect scheme is the applicationId itself. Build
    // with e.g. `flutter build appbundle --flavor pichu`.
    flavorDimensions += "landscape"
    productFlavors {
        create("pichu") {
            dimension = "landscape"
            applicationId = "cloud.durian.pichu.alcohol.neon.app"
            manifestPlaceholders["appName"] = "LazyTax (Pichu)"
            manifestPlaceholders["logtoRedirectScheme"] = "cloud.durian.pichu.alcohol.neon.app"
            manifestPlaceholders["questWidget"] = "true"
        }
        create("pikachu") {
            dimension = "landscape"
            applicationId = "cloud.durian.pikachu.alcohol.neon.app"
            manifestPlaceholders["appName"] = "LazyTax (Pikachu)"
            manifestPlaceholders["logtoRedirectScheme"] = "cloud.durian.pikachu.alcohol.neon.app"
        }
        create("raichu") {
            dimension = "landscape"
            applicationId = "cloud.durian.raichu.alcohol.neon.app"
            manifestPlaceholders["appName"] = "LazyTax"
            manifestPlaceholders["logtoRedirectScheme"] = "cloud.durian.raichu.alcohol.neon.app"
        }
    }

    // Release signing — use a real upload keystore when one is available. Codemagic
    // sets CM_KEYSTORE_* env vars when the workflow declares `android_signing`;
    // locally you can drop an `android/key.properties`. Falls back to the debug key
    // when neither is present, so `flutter run --release` and local APKs still work.
    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    }
    val cmKeystorePath: String? = System.getenv("CM_KEYSTORE_PATH")
    val hasReleaseSigning = cmKeystorePath != null || keystorePropertiesFile.exists()

    signingConfigs {
        create("release") {
            if (cmKeystorePath != null) {
                storeFile = file(cmKeystorePath)
                storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("CM_KEY_ALIAS")
                keyPassword = System.getenv("CM_KEY_PASSWORD")
            } else if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                // No keystore configured (local dev) — debug-sign so builds still run.
                signingConfigs.getByName("debug")
            }
            // Copy PNGs into the bundle verbatim: scripts/ci/stamp-android.sh swaps
            // launcher icons per landscape by matching repo bytes 1:1 (crunching
            // would make the AAB bytes diverge from the repo files). The launcher
            // art is a few KB — the size win from crunching is noise.
            isCrunchPngs = false
        }
    }
}

flutter {
    source = "../.."
}

// RevenueCat (purchases_flutter) pulls in the old kotlin-android-extensions
// runtime, whose kotlinx.android.parcel classes duplicate the ones in
// kotlin-parcelize-runtime. Keep only kotlin-parcelize-runtime.
configurations.all {
    exclude(group = "org.jetbrains.kotlin", module = "kotlin-android-extensions-runtime")
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // RevenueCatTestStore sets pichu up as purchases_flutter 11.0.7 does: the
    // same purchases-hybrid-common as that plugin (its common_version).
    implementation("com.revenuecat.purchases:purchases-hybrid-common:20.16.0")
    // InviteHandoff: the invite link in Play's install referrer.
    implementation("com.android.installreferrer:installreferrer:2.2")
    // JVM tests for the widgets' pure logic (src/test; `pls test:android`).
    testImplementation("junit:junit:4.13.2")
}
