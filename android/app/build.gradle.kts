import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Moments by FCM (T096). The Firebase client config is the owner's: until google-services.json is in
// this folder the plugin is skipped, Firebase is not initialised and push stays off.
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

// Release signing with the owner's upload key for Play (docs/android-release.md). The key and its
// passwords live only on the owner's computer, in android/keystore.properties (gitignored); without
// that file release builds are left unsigned.
val keystore = rootProject.file("keystore.properties").takeIf { it.exists() }?.let { f ->
    Properties().also { p -> f.inputStream().use { p.load(it) } }
}

android {
    namespace = "app.askyaway.android"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        // Final (confirmed by the owner 2026-12-14); mirrors the iOS bundle id (app.askyaway.ios).
        applicationId = "app.askyaway.android"
        minSdk = 26
        targetSdk = 37
        // Every Play upload needs a higher number: pass it with -PversionCode=N.
        versionCode = (findProperty("versionCode") as String?)?.toInt() ?: 1
        versionName = "0.1.0"
    }

    keystore?.let { k ->
        signingConfigs {
            create("release") {
                storeFile = rootProject.file(k.getProperty("storeFile"))
                storePassword = k.getProperty("storePassword")
                keyAlias = k.getProperty("keyAlias")
                keyPassword = k.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            keystore?.let { signingConfig = signingConfigs.getByName("release") }
        }
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }
}

kotlin {
    jvmToolchain(17)
}

/** Copies the bundled city index (REQ-PLC-002) into the app's assets; /data holds other files too. */
abstract class CityIndexAssets : DefaultTask() {
    @get:InputFile abstract val index: RegularFileProperty
    @get:OutputDirectory abstract val outputDir: DirectoryProperty

    @TaskAction
    fun copy() {
        val target = outputDir.get().file(index.get().asFile.name).asFile
        index.get().asFile.copyTo(target, overwrite = true)
    }
}

val cityIndexAssets = tasks.register<CityIndexAssets>("cityIndexAssets") {
    index.set(rootProject.layout.projectDirectory.file("../data/city-index.v1.json.gz"))
}

androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(cityIndexAssets, CityIndexAssets::outputDir)
    }
}

dependencies {
    implementation(project(":core"))
    implementation(project(":sky"))
    implementation("androidx.glance:glance-appwidget:1.2.0")
    // The version Glance already brings in; the 15-minute widget refresh (T095).
    implementation("androidx.work:work-runtime-ktx:2.7.1")
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.core:core-ktx:1.19.1")
    // Topic subscriptions and data-only moment pushes (REQ-MOM-001); no Analytics.
    implementation("com.google.firebase:firebase-messaging:26.0.3")
    // Purchases (T098, REQ-PAY-001): checked on the device only, no server.
    implementation("com.android.billingclient:billing-ktx:9.2.1")
    testImplementation(kotlin("test"))
    testImplementation(platform("org.junit:junit-bom:6.1.3"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.withType<Test>().configureEach {
    useJUnitPlatform()
}
