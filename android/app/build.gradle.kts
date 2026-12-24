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
        versionCode = 3
        versionName = "trial-3"
    }

    signingConfigs {
        create("trial") {
            storeFile = file(providers.environmentVariable("JOFFRE_KEYSTORE").getOrElse("trial.jks"))
            storePassword = providers.environmentVariable("JOFFRE_KEYSTORE_PASSWORD").orNull
            keyAlias = "trial"
            keyPassword = providers.environmentVariable("JOFFRE_KEYSTORE_PASSWORD").orNull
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
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("androidx.webkit:webkit:1.14.0")
    implementation("com.google.android.material:material:1.12.0")
}
