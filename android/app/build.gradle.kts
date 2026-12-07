import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val rawStoreFile = keystoreProperties.getProperty("storeFile")?.trim()?.takeIf { it.isNotEmpty() }
    ?: System.getenv("ANDROID_KEYSTORE_PATH")?.trim()?.takeIf { it.isNotEmpty() }
val releaseStorePassword = keystoreProperties.getProperty("storePassword")?.trim()?.takeIf { it.isNotEmpty() }
    ?: System.getenv("ANDROID_KEYSTORE_PASSWORD")?.trim()?.takeIf { it.isNotEmpty() }
val releaseKeyAlias = keystoreProperties.getProperty("keyAlias")?.trim()?.takeIf { it.isNotEmpty() }
    ?: System.getenv("ANDROID_KEY_ALIAS")?.trim()?.takeIf { it.isNotEmpty() }
val releaseKeyPassword = keystoreProperties.getProperty("keyPassword")?.trim()?.takeIf { it.isNotEmpty() }
    ?: System.getenv("ANDROID_KEY_PASSWORD")?.trim()?.takeIf { it.isNotEmpty() }

val resolvedKeystoreFile = rawStoreFile?.let { path ->
    val direct = File(path)
    when {
        direct.isAbsolute -> direct
        rootProject.file(path).exists() -> rootProject.file(path)
        else -> project.file(path)
    }
}

val requireReleaseSigning = System.getenv("ANDROID_REQUIRE_RELEASE_SIGNING")
    .equals("true", ignoreCase = true)
val anyReleaseSigningProvided = keystorePropertiesFile.exists() ||
    listOf(rawStoreFile, releaseStorePassword, releaseKeyAlias, releaseKeyPassword)
        .any { !it.isNullOrBlank() }
val hasCompleteReleaseSigning = !rawStoreFile.isNullOrBlank() &&
    !releaseStorePassword.isNullOrBlank() &&
    !releaseKeyAlias.isNullOrBlank() &&
    !releaseKeyPassword.isNullOrBlank() &&
    resolvedKeystoreFile?.exists() == true

if ((requireReleaseSigning || anyReleaseSigningProvided) && !hasCompleteReleaseSigning) {
    val missing = buildList {
        if (rawStoreFile.isNullOrBlank()) {
            add("storeFile (or ANDROID_KEYSTORE_PATH)")
        } else if (resolvedKeystoreFile?.exists() != true) {
            add("existing keystore file at ${resolvedKeystoreFile?.absolutePath ?: rawStoreFile}")
        }
        if (releaseStorePassword.isNullOrBlank()) add("storePassword (or ANDROID_KEYSTORE_PASSWORD)")
        if (releaseKeyAlias.isNullOrBlank()) add("keyAlias (or ANDROID_KEY_ALIAS)")
        if (releaseKeyPassword.isNullOrBlank()) add("keyPassword (or ANDROID_KEY_PASSWORD)")
    }
    throw GradleException(
        "Android release signing configuration is incomplete or required " +
            "(missing: ${missing.joinToString(", ")}). " +
            "Provide android/key.properties or ANDROID_KEYSTORE_* environment variables.",
    )
}

android {
    namespace = "com.example.password_manager"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.password_manager"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasCompleteReleaseSigning) {
            create("release") {
                storeFile = resolvedKeystoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Use fixed release signing when configured; fall back to debug for local convenience.
            signingConfig = if (hasCompleteReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.biometric:biometric:1.1.0")
}
