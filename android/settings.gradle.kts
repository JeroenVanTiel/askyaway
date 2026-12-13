// A Sky Away for Android (S13). `core` is plain Kotlin (JVM) so the sky model, city search and
// place-file code are tested without the Android SDK; `app` and `widget` follow once the SDK is set up.
pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
        google()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        mavenCentral()
        google()
    }
}

rootProject.name = "askyaway"
include(":core")
