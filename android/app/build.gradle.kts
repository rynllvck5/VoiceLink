import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing keys live in android/key.properties (not in git).
// Without that file the release build falls back to the debug key.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.offlinevoice.offline_voice"
    // permission_handler_android 13.1.1 requires compileSdk 37 (Android 17).
    // targetSdk stays at the Flutter default (36).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // App ID: approved in D-13 (personal use).
        applicationId = "com.offlinevoice.app"
        // Android 7.0+. flutter_webrtc needs 23+, shared_preferences lists 24+.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter (armeabi-v7a 1000, arm64-v8a 2000, x86_64 4000).
        // Keep the build number in pubspec.yaml above 4007 so a universal APK can update
        // a split install. (https://flutter.dev/to/apk-splits)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                // Sign with all schemes: v1 for old phones and some OEM installers,
                // v2 for Android 7+, v3 for Android 9+.
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Fallback only: never use the debug key for public releases.
                signingConfigs.getByName("debug")
            }
            // flutter_webrtc needs keep rules for release builds (see android/proguard-rules.pro).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
    // Needed to compile against flutter_webrtc's audio processing hook.
    implementation("io.github.webrtc-sdk:android:150.7871.10")
}
