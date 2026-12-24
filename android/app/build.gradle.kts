import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "io.dupuis.joffre"
    compileSdk = 36

    defaultConfig {
        applicationId = "ca.joffre.app"
        minSdk = 28
        targetSdk = 36
        versionCode = 5
        versionName = "1.0"
    }

    signingConfigs {
        listOf("play", "trial").forEach { name ->
            create(name) {
                storeFile = file(providers.environmentVariable("JOFFRE_KEYSTORE").getOrElse("$name.jks"))
                storePassword = providers.environmentVariable("JOFFRE_KEYSTORE_PASSWORD").orNull
                keyAlias = name
                keyPassword = providers.environmentVariable("JOFFRE_KEYSTORE_PASSWORD").orNull
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Joffre dev")
            buildConfigField("String", "SITE", "\"http://localhost:3000\"")
            manifestPlaceholders["cleartext"] = "true"
        }
        release {
            signingConfig = signingConfigs.getByName("play")
            resValue("string", "app_name", "Joffre")
            buildConfigField("String", "SITE", "\"https://joffre.ca\"")
            manifestPlaceholders["cleartext"] = "false"
        }
        create("trial") {
            initWith(getByName("release"))
            versionNameSuffix = "-trial"
            signingConfig = signingConfigs.getByName("trial")
            resValue("string", "app_name", "Joffre trial")
            matchingFallbacks += "release"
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

androidComponents {
    onVariants(selector().withBuildType("trial")) { variant ->
        variant.applicationId.set("io.dupuis.joffre.trial")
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
