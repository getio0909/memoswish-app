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

    // AGP 9 默认关闭资源值生成，原生构建依赖这些原生身份资源。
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

    // 保留发布工作流使用的 community 变体名。
    flavorDimensions += "edition"
    productFlavors {
        create("community") {
            dimension = "edition"
            resValue("string", "memoswish_edition", "community")
            resValue("string", "memoswish_namespace", "")
            resValue("string", "memoswish_callback_scheme", "com.memoswish.app")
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

    // 原生库压缩后放进安装包，下载更小，安装后占用更多；听写和跟读的运行库只带 64 位 ARM，其他手机由学习者自己对照。
    packaging {
        jniLibs {
            useLegacyPackaging = true
            excludes += listOf("lib/armeabi-v7a", "lib/x86", "lib/x86_64").map { "$it/libonnxruntime*.so" }
            // 只用 C 接口，不带 Java 绑定。
            excludes += "lib/arm64-v8a/libonnxruntime4j_jni.so"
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
    // 换版本时同步更新 tool/android-release-native.mjs 与 docs/licensing/practice-models.md。
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.32.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.17")
}
