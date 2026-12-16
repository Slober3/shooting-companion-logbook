import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = providers.environmentVariable("LOGBOOK_SIGNING_PROPERTIES")
    .orNull?.let { file(it) } ?: rootProject.file("key.properties")
val releaseKey = Properties().apply { if (signingFile.exists()) signingFile.inputStream().use { load(it) } }

android {
    namespace = "app.shootingcompanion.logbook"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.shootingcompanion.logbook"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 33
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("alpha") {
            if (signingFile.exists()) {
                storeFile = file(releaseKey["storeFile"] as String)
                storePassword = releaseKey["storePassword"] as String
                keyAlias = releaseKey["keyAlias"] as String
                keyPassword = releaseKey["keyPassword"] as String
            }
        }
    }
    buildTypes {
        release {
            // The private alpha signing key is separate from Android's debug key.
            signingConfig = signingConfigs.getByName("alpha")
            ndk {
                // The first public Android release is intentionally arm64-only.
                // Flutter's target-platform limits AOT output but does not
                // automatically filter every FFI plugin library.
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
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

dependencies {
    implementation("androidx.activity:activity:1.13.0")
    val cameraVersion = "1.7.0"
    for (module in listOf("core", "camera2", "lifecycle", "view")) {
        implementation("androidx.camera:camera-$module:$cameraVersion")
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        // Native-assets plugins can contribute libraries outside the app
        // module's ndk.abiFilters. Strip every non-arm64 payload from the
        // release variant while retaining x86_64 for debug/emulator builds.
        variant.packaging.jniLibs.excludes.add("**/armeabi-v7a/**")
        variant.packaging.jniLibs.excludes.add("**/x86/**")
        variant.packaging.jniLibs.excludes.add("**/x86_64/**")
    }
}
