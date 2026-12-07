plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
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

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
