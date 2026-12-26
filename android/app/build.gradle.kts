import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. The upload key's details are in android/key.properties,
// which is git-ignored and never committed (see docs/process/release.md and
// android/key.properties.example). Google Play App Signing holds the app
// signing key; this file only points at the upload key.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties =
    Properties().apply {
        if (keystorePropertiesFile.exists()) {
            keystorePropertiesFile.inputStream().use { load(it) }
        }
    }
val signingKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")

/** Why a release build cannot be signed, or null when it can. */
fun releaseSigningProblem(): String? {
    if (!keystorePropertiesFile.exists()) {
        return "android/key.properties is missing."
    }
    val missing = signingKeys.filter { keystoreProperties.getProperty(it).isNullOrBlank() }
    if (missing.isNotEmpty()) {
        return "android/key.properties has no value for: ${missing.joinToString()}."
    }
    val store = rootProject.file(keystoreProperties.getProperty("storeFile"))
    if (!store.exists()) {
        return "The keystore named by storeFile in android/key.properties does not exist: $store"
    }
    return null
}

// The Google Maps SDK client key, from android/secrets.properties
// (git-ignored; copy android/secrets.properties.example). Never in this file
// or the manifest. Without it the app builds, and the map step says the map
// is unavailable. Setup and key restrictions: docs/sop/google-maps-setup.md.
val secretsPropertiesFile = rootProject.file("secrets.properties")
val secretsProperties =
    Properties().apply {
        if (secretsPropertiesFile.exists()) {
            secretsPropertiesFile.inputStream().use { load(it) }
        }
    }

android {
    namespace = "com.swanlabstechnologies.viramo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.swanlabstechnologies.viramo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["mapsApiKey"] = secretsProperties.getProperty("MAPS_API_KEY", "")
    }

    signingConfigs {
        // Only when key.properties is complete. Without it the release
        // build stops (below); it never falls back to the debug key.
        if (releaseSigningProblem() == null) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                // Read as templates: the values come from the untracked
                // file, never from this one.
                storePassword = "${keystoreProperties.getProperty("storePassword")}"
                keyPassword = "${keystoreProperties.getProperty("keyPassword")}"
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
            // R8: shrink and obfuscate. proguard-rules.pro keeps what the
            // payment checkout and the Flutter embedding need at run time.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// Kotlin 2.3 no longer accepts android { kotlinOptions { } }.
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}

// A release build without the upload key fails here, with how to fix it,
// instead of producing an unsigned or debug-signed build.
gradle.taskGraph.whenReady {
    val buildsRelease =
        allTasks.any { it.project == project && it.name.contains("Release") }
    val problem = releaseSigningProblem()
    if (buildsRelease && problem != null) {
        throw GradleException(
            """
            |Cannot sign the release build: $problem
            |
            |Release builds are signed with the upload key; there is no fallback to the debug key.
            |1. Get the upload keystore from the technical lead (or create one: docs/process/release.md).
            |2. Copy android/key.properties.example to android/key.properties.
            |3. Fill in storeFile, storePassword, keyAlias and keyPassword.
            |android/key.properties is git-ignored: never commit it or the keystore.
            """.trimMargin(),
        )
    }
}

// Firebase reads android/app/google-services.json (not in the repository:
// it comes from the Firebase console). Without it the app builds and runs
// with push notifications off, instead of failing the build.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
