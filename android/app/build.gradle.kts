import java.util.Properties
import com.google.gms.googleservices.GoogleServicesTask

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// Only mobile-safe public values are accepted. An unconfigured build stays offline.
val cloudConfig = Properties().apply {
    val config = rootProject.file("../.env.supabase")
    if (config.isFile) config.inputStream().use { load(it) }
}
val cloudUrl = cloudConfig.getProperty("SUPABASE_URL", "")
val cloudKey = cloudConfig.getProperty("SUPABASE_PUBLISHABLE_KEY", "")
require(cloudUrl.isEmpty() || cloudUrl.matches(Regex("https://[a-z0-9]{20}[.]supabase[.]co")))
require(cloudKey.isEmpty() || cloudKey.matches(Regex("sb_publishable_[a-zA-Z0-9_-]+")))

android {
    namespace = "com.masroofi.masroofi_ai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        // flutter_local_notifications يتطلب desugaring لواجهات java.time.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.masroofi.masroofi_ai"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("prod") {
            dimension = "environment"
            buildConfigField("String", "CLOUD_URL", "\"$cloudUrl\"")
            buildConfigField("String", "CLOUD_KEY", "\"$cloudKey\"")
        }
        create("qa") {
            dimension = "environment"
            applicationIdSuffix = ".qa"
            buildConfigField("String", "CLOUD_URL", "\"\"")
            buildConfigField("String", "CLOUD_KEY", "\"\"")
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // R8: تصغير الكود وإزالة الموارد غير المستخدمة وتشويش الأسماء.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }
}

dependencies {
    implementation("androidx.work:work-runtime:2.10.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.compose.foundation:foundation:1.11.4")
    implementation("androidx.compose.animation:animation:1.11.4")
    implementation("androidx.compose.material3:material3:1.4.0")
    // Both manifests reference native FCM classes. FlutterFire only exposes them at runtime.
    implementation("com.google.firebase:firebase-messaging:26.0.2")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.14.1")
}

// The prod task still fails if its configuration is missing. QA has no client.
tasks.withType<GoogleServicesTask>().configureEach {
    if (name.startsWith("processQa")) enabled = false
}

// Robolectric must package merged assets after Flutter copies its assets.
listOf("ProdDebug", "QaDebug").forEach { variant ->
    tasks.matching { it.name == "package${variant}UnitTestForUnitTest" }.configureEach {
        dependsOn("copyFlutterAssets$variant")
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
