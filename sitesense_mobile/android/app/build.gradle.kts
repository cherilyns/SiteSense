import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingPropertiesFile = rootProject.file("key.properties")
val signingProperties = Properties().apply {
    if (signingPropertiesFile.exists()) {
        signingPropertiesFile.inputStream().use { load(it) }
    }
}

fun requireReleaseSigning() {
    check(signingPropertiesFile.exists()) {
        "Release signing requires android/key.properties. See docs/BUILD.md in the repository root. Use flutter build apk --debug for prototype installation."
    }
    listOf("keyAlias", "keyPassword", "storeFile", "storePassword").forEach { key ->
        check(!signingProperties.getProperty(key).isNullOrBlank()) {
            "Missing release signing property: $key"
        }
    }
    check(file(signingProperties.getProperty("storeFile")).isFile) {
        "The release keystore file specified in android/key.properties does not exist."
    }
}

if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }) {
    requireReleaseSigning()
}

android {
    namespace = "edu.sitesense.sitesense_mobile"
    // Bluetooth and permission plugins require Android API 37.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "edu.sitesense.sitesense_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingPropertiesFile.exists()) {
            create("release") {
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
                storeFile = signingProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = signingProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Debug builds need no private key. A release build must never silently use it.
tasks.configureEach {
    if (name == "validateSigningRelease" || name == "packageRelease" || name == "signReleaseBundle") {
        doFirst {
            requireReleaseSigning()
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
