import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.griotcowrie.griot_cowrie"
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    // Some bundled third-party native libraries (notably ZEGO) do not expose
    // strip-compatible symbols. Keep their symbols in the bundle so Gradle
    // can package the release AAB instead of failing during stripDebugSymbols.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.griotcowrie.griot_cowrie"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    } else {
        logger.warn("No android/key.properties found; configure a release keystore before publishing.")
    }

    // ZEGO Express exposes several Android bridge methods and native helper
    // classes through reflection. R8 shrinking/obfuscation removes or renames
    // those classes in release builds, causing calls to end immediately while
    // debug builds continue to work. Keep the release runtime unshrunk until
    // the ZEGO plugin ships complete consumer rules for its bridge.
    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            isShrinkResources = false
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }


}
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    // The native background call bridge receives FCM messages before Flutter
    // is running, so this app module must compile against Firebase Messaging
    // directly (the Flutter plugin dependency is not exposed to Kotlin).
    implementation("com.google.firebase:firebase-messaging:24.1.2")
    implementation("com.google.android.gms:play-services-appset:16.0.2")
    implementation("com.google.android.gms:play-services-ads-identifier:18.2.0")
    implementation("com.google.android.gms:play-services-basement:18.3.0")
}
