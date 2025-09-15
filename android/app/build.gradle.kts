// android/app/build.gradle.kts  (APP LEVEL)

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")

    // Flutter Gradle Plugin MUST come after Android/Kotlin
    id("dev.flutter.flutter-gradle-plugin")

    // 🔔 Firebase Google Services (app-level, apply false YOK)
    id("com.google.gms.google-services")
}

android {
    namespace = "com.example.fisilti"          // Manifest’teki package’la aynı olsun
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.fisilti"  // Paket adın
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Şimdilik debug imzasıyla
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Firebase bağımlılıklarını BOM ile yönet (sürüm çakışmaz)
    implementation(platform("com.google.firebase:firebase-bom:33.4.0"))
    // (Flutter plugin’leri gerekli lib’leri ekler; ekstra eklemek gerekmeyebilir)
}