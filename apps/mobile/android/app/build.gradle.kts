plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.studycoach.study_coach"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.studycoach.study_coach"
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

    val releaseEnv = listOf(
        "ANDROID_KEYSTORE_PATH", "ANDROID_STORE_PASSWORD",
        "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD"
    ).associateWith { System.getenv(it).orEmpty() }
    val hasSigning = releaseEnv.values.any { it.isNotBlank() }
    if (hasSigning) {
        require(releaseEnv.values.all { it.isNotBlank() }) {
            "All four Android signing variables must be supplied together."
        }
        signingConfigs.create("staging") {
            storeFile = file(releaseEnv.getValue("ANDROID_KEYSTORE_PATH"))
            storePassword = releaseEnv.getValue("ANDROID_STORE_PASSWORD")
            keyAlias = releaseEnv.getValue("ANDROID_KEY_ALIAS")
            keyPassword = releaseEnv.getValue("ANDROID_KEY_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasSigning) "staging" else "debug")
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
