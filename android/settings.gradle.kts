// A Sky Away for Android (S13). `core` is plain Kotlin (JVM) so the sky model, city search and
// place-file code are tested without the Android SDK; `app` and `widget` are the Android modules.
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
include(":core", ":app", ":widget")
