import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after Android and Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

// BUILD88: one project-local signing key is shared by every development PC.
// Run 1_INIT_SHARED_SIGNING.bat once before the first release build.
val signingProperties = Properties()
val signingPropertiesFile = rootProject.file("key.properties")
if (signingPropertiesFile.exists()) {
    signingPropertiesFile.inputStream().use { signingProperties.load(it) }
}

android {
    // LOCKED: do not change namespace/applicationId between PCs or builds.
    namespace = "com.example.field_report_mvp"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }


    defaultConfig {
        // LOCKED: changing this makes Android treat it as a different app.
        applicationId = "com.example.field_report_mvp"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // NOTEBOOK TEST MODE: debug builds have a separate package id and Android's
    // ordinary debug signing. They never replace the user's existing app.
    // Release builds retain the original applicationId and require the
    // original project signing certificate for safe updates.
    signingConfigs {
        val keyStoreName = signingProperties.getProperty("storeFile")
        if (signingPropertiesFile.exists() && !keyStoreName.isNullOrBlank() &&
            rootProject.file(keyStoreName).isFile) {
            create("fieldReportShared") {
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
                storeFile = rootProject.file(keyStoreName)
                storePassword = signingProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        getByName("debug") {
            // Separate app/data namespace avoids INSTALL_FAILED_UPDATE_INCOMPATIBLE.
            // Install alongside BUILD135, whose CI debug signing key differs.
            applicationIdSuffix = ".notebooktest140"
            versionNameSuffix = "-notebooktest"
            signingConfig = signingConfigs.getByName("debug")
        }
        release {
            val sharedSigning = signingConfigs.findByName("fieldReportShared")
            if (sharedSigning != null) {
                signingConfig = sharedSigning
            } else if (gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }) {
                throw org.gradle.api.GradleException(
                    "Release/update needs ORIGINAL signing files. Do not create a new key to update an installed app."
                )
            }
        }
    }

}

// Kotlin Gradle Plugin 2.2+: use compilerOptions instead of deprecated kotlinOptions.
kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core:1.15.0")
}
