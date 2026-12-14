import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing (spec 010 AC13, docs/release.md): the upload key is read from android/key.properties
// (storeFile, storePassword, keyAlias, keyPassword), which is never committed (.gitignore, checked by
// `git check-ignore`). Without it a local release build falls back to the debug key with a warning, so
// `flutter run --release` still works; a CI bundle (CI set) without it fails instead of shipping a debug-signed
// bundle.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasUploadKey = keystorePropertiesFile.exists()
if (hasUploadKey) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val buildingBundle = gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }
if (!hasUploadKey && buildingBundle && System.getenv("CI") != null) {
    throw GradleException(
        "android/key.properties is missing: a release bundle must be signed with the upload key " +
            "(docs/release.md). It is never debug-signed in CI.",
    )
}

android {
    namespace = "com.omar.voxa"
    // Pinned explicitly (not flutter.*) so SDK levels are reviewable for store compliance.
    // 37 because permission_handler_android 14.x (permission_handler 13) requires it
    // (AAR metadata check). Compile-time only: targetSdk (runtime behaviour) stays 36.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.omar.voxa"
        // Android 7.0; at or above the Flutter SDK minimum.
        minSdk = 24
        // Google Play: from Aug 31 2026 new apps and updates must target API 36 (Android 16).
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                fun required(name: String): String = keystoreProperties.getProperty(name)?.takeIf { it.isNotBlank() }
                    ?: throw GradleException("android/key.properties has no $name (docs/release.md)")
                storeFile = rootProject.file(required("storeFile"))
                storePassword = required("storePassword")
                keyAlias = required("keyAlias")
                keyPassword = required("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasUploadKey) {
                signingConfig = signingConfigs.getByName("upload")
            } else {
                logger.warn(
                    "WARNING: android/key.properties not found: this release build is signed with the DEBUG key. " +
                        "It runs locally but cannot be uploaded to Google Play (docs/release.md).",
                )
                signingConfig = signingConfigs.getByName("debug")
            }
            // R8 (code shrinking and obfuscation) stays on, as the Flutter Gradle plugin sets it for release
            // builds; no keep rules are needed by the current plugins (smoke-tested on the emulator, spec 010).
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
