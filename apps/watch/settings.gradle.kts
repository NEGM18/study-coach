// Study Coach watch app (Wear OS). Open this folder in Android Studio.
//
// `:nudge-core` is the trigger logic in plain Kotlin and needs no Android SDK.
// `:app` is the Wear OS app and needs the Android SDK and Google's Maven.
// Build and test only the logic with: ./gradlew :nudge-core:test -Pwatch.coreOnly=true

pluginManagement {
    val isCoreOnly = providers.gradleProperty("watch.coreOnly").orNull == "true"
    repositories {
        if (!isCoreOnly) {
            google()
        }
        mavenCentral()
        gradlePluginPortal()
    }
    plugins {
        // Same versions as the phone app in apps/mobile/android.
        id("com.android.application") version "9.3.1"
        id("org.jetbrains.kotlin.android") version "2.4.20"
        id("org.jetbrains.kotlin.plugin.compose") version "2.4.20"
        id("org.jetbrains.kotlin.jvm") version "2.4.20"
    }
}

val isCoreOnly = providers.gradleProperty("watch.coreOnly").orNull == "true"

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        if (!isCoreOnly) {
            google()
        }
        mavenCentral()
    }
}

rootProject.name = "study-coach-watch"

include(":nudge-core")
if (!isCoreOnly) {
    include(":app")
}
