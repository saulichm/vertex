import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing from key.properties (not in the repo). The file is read
// from android/ or, so that the passwords need not sit inside the
// checkout, from a folder `secrets` next to the repository:
//   storeFile=/path/to/upload-keystore.jks   (relative: to android/app)
//   storePassword=…
//   keyAlias=upload
//   keyPassword=…
// Without the file a release build stops. A release APK for local testing
// may be signed with the debug key when that is asked for explicitly:
//   ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release
// (scripts/install_android.sh sets it). A release AAB always needs the real
// key: it is only meant for the Play Store, which rejects the debug key.
val keystorePropertiesFile = listOf(
    rootProject.file("key.properties"),
    rootProject.file("../../secrets/key.properties"),
).firstOrNull { it.isFile } ?: rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.isFile
val keystoreProperties = Properties().apply {
    if (hasReleaseKey) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
if (hasReleaseKey) {
    val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { keystoreProperties.getProperty(it).isNullOrBlank() }
    if (missing.isNotEmpty()) {
        throw GradleException(
            "$keystorePropertiesFile is incomplete, missing: " +
                missing.joinToString(", ") +
                ". Setup: docs/releasing.md.",
        )
    }
    val keystore = file(keystoreProperties.getProperty("storeFile"))
    if (!keystore.isFile) {
        throw GradleException(
            "$keystorePropertiesFile: storeFile not found: $keystore " +
                "(relative paths start at android/app).",
        )
    }
}
val allowDebugSigning =
    providers.gradleProperty("allowDebugSigning").orNull.toBoolean()

// Checked once Gradle knows which tasks run, so task abbreviations and
// aggregate tasks such as `assemble` are covered as well.
gradle.taskGraph.whenReady {
    if (hasReleaseKey) return@whenReady
    val names = allTasks.filter { it.project == project }.map { it.name }
    if ("signReleaseBundle" in names || "packageReleaseBundle" in names) {
        throw GradleException(
            "A release AAB needs a real key, but key.properties is missing. " +
                "Setup: docs/releasing.md.",
        )
    }
    if ("packageRelease" in names && !allowDebugSigning) {
        throw GradleException(
            "A release APK needs a real key, but key.properties is missing. " +
                "For local testing only, sign with the debug key: set " +
                "ORG_GRADLE_PROJECT_allowDebugSigning=true or use " +
                "scripts/install_android.sh. Setup: docs/releasing.md.",
        )
    }
}

android {
    namespace = "de.saulich.vertex"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "de.saulich.vertex"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Concept chapter 15, default: Android 8 (API 26).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without a real key the checks above decide whether the debug
            // key may sign.
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
