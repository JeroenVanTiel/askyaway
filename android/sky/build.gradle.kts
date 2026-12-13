plugins {
    id("com.android.library")
}

android {
    namespace = "app.askyaway.sky"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        minSdk = 26
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

// The sky art (sky.v3.json) comes straight from the repository's /assets/sky, shared with web and iOS.
androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addStaticSourceDirectory(rootProject.file("../assets/sky").absolutePath)
    }
}

dependencies {
    api(project(":core"))
}
