import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 签名材料只从环境或未跟踪文件读取，缺项不影响调试构建。
val keyProperties = Properties()
val keyPropertiesFile = rootProject.file("key.properties")
if (keyPropertiesFile.isFile) {
    keyPropertiesFile.inputStream().use { keyProperties.load(it) }
}
fun signingInput(environment: String, property: String): String? =
    System.getenv(environment)?.takeIf { it.isNotBlank() }
        ?: keyProperties.getProperty(property)?.takeIf { it.isNotBlank() }

val releaseStorePath = signingInput("ANDROID_KEYSTORE_PATH", "storeFile")
val releaseStorePassword = signingInput("ANDROID_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingInput("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingInput("ANDROID_KEY_PASSWORD", "keyPassword")
val releaseSigningReady = listOf(releaseStorePath, releaseStorePassword, releaseKeyAlias, releaseKeyPassword)
    .all { it != null }

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    doLast {
        check(releaseSigningReady) {
            "Release signing is required. Set ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, " +
                "ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD, or android/key.properties."
        }
        check(rootProject.file(releaseStorePath!!).isFile) {
            "Release keystore is missing. Check ANDROID_KEYSTORE_PATH or storeFile in android/key.properties."
        }
    }
}

// 每个发行变体必须通过签名检查，禁止无签名或调试密钥回退。
tasks.configureEach {
    if (name.matches(Regex("pre.*ReleaseBuild"))) {
        dependsOn(validateReleaseSigning)
    }
}

android {
    namespace = "com.memoswish.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // AGP 9 默认关闭资源值生成，两个版本均依赖这些原生身份资源。
    buildFeatures {
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.memoswish.app"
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

    flavorDimensions += "edition"
    productFlavors {
        create("community") {
            dimension = "edition"
            resValue("string", "memoswish_edition", "community")
            resValue("string", "memoswish_namespace", "")
            resValue("string", "memoswish_callback_scheme", "com.memoswish.app")

            manifestPlaceholders["editionIcon"] = "@mipmap/ic_launcher"
        }
        create("commercial") {
            dimension = "edition"
            applicationIdSuffix = ".commercial"
            resValue("string", "memoswish_edition", "commercial")
            resValue("string", "memoswish_namespace", "commercial")
            resValue("string", "memoswish_callback_scheme", "com.memoswish.app.commercial")

            manifestPlaceholders["editionIcon"] = "@mipmap/ic_launcher"
        }
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = rootProject.file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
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

// 原生状态机在 JVM 执行，不依赖设备或 Android 框架 mock。
dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.17")
}
