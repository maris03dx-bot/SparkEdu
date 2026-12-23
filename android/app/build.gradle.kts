import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")

if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.sparkedu.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

dependencies {
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
}    

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.sparkedu.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    
signingConfigs {
    create("release") {
        val alias = keystoreProperties.getProperty("keyAlias")
        val keyPass = keystoreProperties.getProperty("keyPassword")
        val storePath = keystoreProperties.getProperty("storeFile")
        val storePass = keystoreProperties.getProperty("storePassword")

        if (!alias.isNullOrBlank() &&
            !keyPass.isNullOrBlank() &&
            !storePath.isNullOrBlank() &&
            !storePass.isNullOrBlank()
        ) {
            keyAlias = alias
            keyPassword = keyPass
            storeFile = file(storePath)
            storePassword = storePass
        }
    }
}

buildTypes {
    getByName("debug") {
        signingConfig = signingConfigs.getByName("debug")
    }

    getByName("release") {
        val releaseSigningAvailable =
            listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
                .all { !keystoreProperties.getProperty(it).isNullOrBlank() }

        if (releaseSigningAvailable) {
            signingConfig = signingConfigs.getByName("release")
        } else {
            // For local Android testing only.
            // Never create production releases without a release keystore.
            signingConfig = signingConfigs.getByName("debug")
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