group = "me.carda.awesome_notifications_airship"
version = "1.0-SNAPSHOT"

// The framework proxy airship_flutter 13.0.0 depends on (Airship SDK 21.0.2).
val airshipProxyVersion = "16.0.1"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
    id("jacoco")
}

android {
    namespace = "me.carda.awesome_notifications_airship"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        // The Airship SDK 21 (airship_flutter 13) needs Android 8.0.
        minSdk = 26
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            isReturnDefaultValues = true
            all {
                it.outputs.upToDateWhen { false }
                it.testLogging { events("passed", "skipped", "failed") }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // The core plugin module (which compiles AndroidAwnCore in): the pushes are
    // shown through its Flutter-free engine, also while the app is terminated.
    implementation(project(":awesome_notifications"))

    // The Airship SDK, as airship_flutter brings it (its framework proxy pulls
    // urbanairship-core and -fcm). Compile only: the app runs the version
    // airship_flutter resolves, so this package never pins another one.
    compileOnly("com.urbanairship.android:airship-framework-proxy:$airshipProxyVersion")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.mockito:mockito-core:5.14.2")
    testImplementation("org.json:json:20240303")
    testImplementation("org.robolectric:robolectric:4.14.1")
    testImplementation("androidx.test:core-ktx:1.6.1")
    testImplementation("com.urbanairship.android:airship-framework-proxy:$airshipProxyVersion")
}

// Unit-test coverage (JaCoCo). Robolectric loads the classes in its own
// sandbox classloader; the agent only counts them with includeNoLocationClasses.
tasks.withType<Test>().configureEach {
    extensions.configure<JacocoTaskExtension> {
        isIncludeNoLocationClasses = true
        excludes = listOf("jdk.internal.*")
    }
}

tasks.register<JacocoReport>("awnCoverageReport") {
    dependsOn("testDebugUnitTest")
    executionData.setFrom(fileTree(layout.buildDirectory).include("**/testDebugUnitTest.exec"))
    classDirectories.setFrom(
        fileTree(layout.buildDirectory.dir("tmp/kotlin-classes/debug")) { exclude("**/R.class", "**/R$*.class", "**/BuildConfig.class") }
    )
    sourceDirectories.setFrom(files("src/main/kotlin", "src/main/java"))
    reports {
        xml.required.set(true)
        html.required.set(false)
    }
}

// Kotlin's incremental compilation loses classes when the package moves to
// another folder (the pub cache has one per version) and a plugin it depends
// on changes: the old class is deleted and the same source, at its new path,
// is not compiled. A changed input of the task compiles everything again.
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    inputs.property("packageDirectory", projectDir.path)
}
