import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Same signing properties as the native apps: the repository's local.properties.
val signing = Properties().apply {
    val file = rootProject.file("../../local.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val releaseKeystore = signing.getProperty("storeFile")?.let { file(it) }?.takeIf { it.exists() }

android {
    namespace = "com.idlix.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
    }

    // Application ids match the native apps so updates install in place.
    flavorDimensions += "device"
    productFlavors {
        create("mobile") {
            dimension = "device"
            applicationId = "com.idlix.mobile"
            versionCode = 10
            versionName = "1.0.9"
            resValue("string", "app_name", "IDLIX")
        }
        create("tv") {
            dimension = "device"
            applicationId = "com.idlix.tv"
            versionCode = 14
            versionName = "1.0.13"
            resValue("string", "app_name", "IDLIX TV")
        }
    }

    buildFeatures {
        resValues = true
    }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = releaseKeystore
                storePassword = signing.getProperty("storePassword")
                keyAlias = signing.getProperty("keyAlias")
                keyPassword = signing.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
        }
        release {
            // Without a keystore the APK is debug-signed: fine for testing, not for release.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
    implementation("androidx.core:core-ktx:1.15.0")
}
