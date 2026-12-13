plugins {
    kotlin("jvm")
    kotlin("plugin.serialization")
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    testImplementation(kotlin("test"))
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
}
