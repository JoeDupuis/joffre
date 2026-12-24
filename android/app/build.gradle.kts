import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "io.dupuis.joffre"
    compileSdk = 36

    defaultConfig {
        applicationId = "io.dupuis.joffre.trial"
        minSdk = 28
        targetSdk = 36
        versionCode = 2
        versionName = "trial-2"
    }

    signingConfigs {
        create("trial") {
            storeFile = file(providers.environmentVariable("JOFFRE_KEYSTORE").getOrElse("trial.jks"))
            storePassword = "joffre-trial"
            keyAlias = "trial"
            keyPassword = "joffre-trial"
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
            signingConfig = signingConfigs.getByName("trial")
            buildConfigField("String", "SITE", "\"http://localhost:3000\"")
            manifestPlaceholders["cleartext"] = "true"
        }
        release {
            signingConfig = signingConfigs.getByName("trial")
            buildConfigField("String", "SITE", "\"https://joffre.dupuis.io\"")
            manifestPlaceholders["cleartext"] = "false"
        }
    }

    buildFeatures {
        buildConfig = true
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
    implementation("dev.hotwire:core:1.5.0")
    implementation("dev.hotwire:navigation-fragments:1.5.0")
    implementation("androidx.webkit:webkit:1.13.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("com.google.androidbrowserhelper:androidbrowserhelper:2.8.0")
}
