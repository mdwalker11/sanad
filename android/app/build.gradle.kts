plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "ly.sanad.sanad"
    compileSdk = flutter.compileSdkVersion
    // مثبّت صراحةً: إضافات app_links وshared_preferences_android وurl_launcher_android
    // تتطلب 28.2.13676358، وهو أعلى من افتراضي Flutter (متوافق رجعياً).
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ly.sanad.sanad"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // بوابة توقيع الإنتاج (أعيد بناؤها 2026-12-06 من توثيق 26/09):
            // - لا يوقَّع إصدار Release بمفتاح Debug أبداً.
            // - عند غياب متغيرات التوقيع يفشل بناء Release برسالة واضحة،
            //   بينما يبقى بناء Debug طبيعياً (إصلاح 08/10 لخلل البوابة الأولى).
            val releaseKeystorePath = System.getenv("SANAD_RELEASE_KEYSTORE")
            val releaseKeystorePassword =
                System.getenv("SANAD_RELEASE_KEYSTORE_PASSWORD")
            val releaseKeyAlias = System.getenv("SANAD_RELEASE_KEY_ALIAS")
            val releaseKeyPassword = System.getenv("SANAD_RELEASE_KEY_PASSWORD")
            val releaseSigningReady = releaseKeystorePath != null &&
                file(releaseKeystorePath).isFile &&
                releaseKeystorePassword != null &&
                releaseKeyAlias != null &&
                releaseKeyPassword != null

            if (releaseSigningReady) {
                signingConfigs {
                    create("release") {
                        storeFile = file(releaseKeystorePath!!)
                        storePassword = releaseKeystorePassword
                        keyAlias = releaseKeyAlias
                        keyPassword = releaseKeyPassword
                    }
                }
                signingConfig = signingConfigs.getByName("release")
            } else {
                val buildingRelease = gradle.startParameter.taskNames.any {
                    it.lowercase().contains("release") ||
                        it.lowercase().contains("bundle")
                }
                if (buildingRelease) {
                    throw GradleException(
                        "Production signing is not configured"
                    )
                }
                signingConfig = signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
