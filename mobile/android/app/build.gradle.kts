import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services") apply false
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").isFile ||
    fileTree("src") { include("**/google-services.json") }.files.isNotEmpty()
) {
    pluginManager.apply("com.google.gms.google-services")
}

val releaseKeyFile = rootProject.file("key.properties")
val releaseKeys = Properties()
if (releaseKeyFile.isFile) {
    releaseKeyFile.inputStream().use(releaseKeys::load)
}

android {
    namespace = "com.solutionbowl.booking_hub"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = providers.gradleProperty("bookingApplicationId")
            .getOrElse("com.solutionbowl.booking_hub")
        manifestPlaceholders["bookingAppName"] = providers.gradleProperty("bookingAppName")
            .getOrElse("Tracely")
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeyFile.isFile) {
            create("release") {
                keyAlias = releaseKeys.getProperty("keyAlias")
                keyPassword = releaseKeys.getProperty("keyPassword")
                storePassword = releaseKeys.getProperty("storePassword")
                storeFile = releaseKeys.getProperty("storeFile")?.let { rootProject.file(it) }
            }
        }
    }

    buildTypes {
        release {
            // Fall back to the debug key when key.properties is absent so the
            // release APK is still signed and installable on a device.
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
