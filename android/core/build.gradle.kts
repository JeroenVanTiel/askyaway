plugins {
    kotlin("jvm")
    kotlin("plugin.serialization")
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
    testImplementation(kotlin("test"))
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.11.0")
    testImplementation(platform("org.junit:junit-bom:6.1.3"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

// The shared fixtures (sky vectors, city-search golden file, place files) are read straight from
// the repository's /fixtures, so Kotlin tests always see the same files as TypeScript and Swift.
sourceSets {
    test {
        resources.srcDir(rootProject.file("../fixtures"))
    }
}

tasks.test {
    useJUnitPlatform()
    // The shipped city index, read by the city-search golden tests.
    systemProperty("askyaway.cityIndex", rootProject.file("../data/city-index.v1.json.gz").absolutePath)
    // The repository root, for tests that compare against /schemas.
    systemProperty("askyaway.repoRoot", rootProject.file("..").absolutePath)
    maxHeapSize = "2g"
    testLogging { events("failed"); showStandardStreams = true; exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL }
}
