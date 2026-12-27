import java.time.LocalDate
import java.time.ZoneId
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val christmas = LocalDate.now(ZoneId.of("America/Toronto")) <= LocalDate.of(2027, 1, 6)

android {
    namespace = "io.dupuis.joffre"
    compileSdk = 36

    defaultConfig {
        applicationId = "ca.joffre.app"
        minSdk = 28
        targetSdk = 36
        versionCode = providers.environmentVariable("JOFFRE_BUILD").map { 100 + it.toInt() }.getOrElse(100)
        versionName = "1.0"
        manifestPlaceholders["icon"] = if (christmas) "@mipmap/ic_launcher_christmas" else "@mipmap/ic_launcher"
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Joffre dev")
            buildConfigField("String", "SITE", "\"http://localhost:3000\"")
            manifestPlaceholders["cleartext"] = "true"
        }
        release {
            resValue("string", "app_name", "Joffre")
            buildConfigField("String", "SITE", "\"https://joffre.ca\"")
            manifestPlaceholders["cleartext"] = "false"
        }
    }

    buildFeatures {
        buildConfig = true
        resValues = true
    }

    bundle {
        language {
            enableSplit = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("androidx.webkit:webkit:1.14.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("org.unifiedpush.android:connector:3.3.6")
    implementation("org.unifiedpush.android:embedded-fcm-distributor:3.1.0")
}
