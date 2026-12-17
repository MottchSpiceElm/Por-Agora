plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val isolatedSessionTest = providers.gradleProperty("paIsolated").orNull == "true"

val signRelease = providers.environmentVariable("PA_SIGN_RELEASE").orNull == "true"

android {
    if (signRelease) {
        val keyFile = file(providers.environmentVariable("PA_KEYSTORE").get()).canonicalFile
        require(keyFile.isFile && !keyFile.toPath().startsWith(rootDir.parentFile.parentFile.canonicalFile.toPath())) {
            "Guarde o keystore fora da árvore do projeto."
        }
        signingConfigs.create("betaRelease") {
            storeFile = keyFile
            storeType = "PKCS12"
            keyAlias = "por-agora"
            storePassword = providers.environmentVariable("PA_STORE_PASSWORD").get()
            keyPassword = storePassword
        }
    }
    namespace = "br.com.por_agora"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }


    buildTypes {
        if (signRelease) {
            getByName("release") {
                signingConfig = signingConfigs.getByName("betaRelease")
            }
        }
        getByName("debug") {
            if (isolatedSessionTest) applicationIdSuffix = ".ensaio"
        }
    }

    defaultConfig {
        applicationId = "br.com.por_agora"

        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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

// Exige habilitação explícita e chave local.
androidComponents {
    beforeVariants(selector().withBuildType("release")) { variant ->
        variant.enable = signRelease
    }
}
