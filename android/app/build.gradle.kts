import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名：android/key.properties 提供密码与 keystore 路径（该文件不入库）。
// 在 CI 上由 workflow 从 secrets 还原；本地缺失时自动回退到 debug 签名。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

// 测试包开关：构建前设 RECIPE_TEST_APP=1，就会换成测试包名和应用名，
// 可以和正式包同时装在一台手机上做对比，彼此数据互不影响。
// 正式构建不设这个变量，包名保持 com.yg.recipe_book 不变。
val testApp = System.getenv("RECIPE_TEST_APP") == "1"

android {
    namespace = "com.yg.recipe_book"
    compileSdk = flutter.compileSdkVersion
    // 本项目没有需要 NDK 编译的原生代码（sqlite3 走预编译 .so），
    // 因此不强制 NDK 版本，避免构建机被迫下载 1GB+ 的 NDK。
    // ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (testApp) "com.yg.recipe_book.test" else "com.yg.recipe_book"
        // 桌面上的名字也分开，装两台时一眼能认出哪个是测试包
        manifestPlaceholders["appLabel"] = if (testApp) "食谱M3E测试" else "我的食谱"
        // ONNX Runtime 的 AAR 自带四个架构的 .so（约 98MB），
        // 不按构建目标裁掉会让每个 APK 都背上全部架构。
        //
        // 注意：--split-per-abi 构建时 Gradle 已经用 splits.abi.filters 指定了架构，
        // 这时再设 ndk.abiFilters 会报 "Conflicting configuration" 直接失败，
        // 所以只有在单架构构建（--target-platform）时才补这一刀。
        val splitPerAbi = project.findProperty("split-per-abi")?.toString() == "true"
        if (!splitPerAbi) {
            ndk {
                abiFilters.clear()
                val targets = (project.findProperty("target-platform") as String?)
                    ?.split(",")
                    ?.map { it.trim() }
                    ?.filter { it.isNotEmpty() }
                    .orEmpty()
                for (t in targets) {
                    when (t) {
                        "android-arm64" -> abiFilters.add("arm64-v8a")
                        "android-arm" -> abiFilters.add("armeabi-v7a")
                        "android-x64" -> abiFilters.add("x86_64")
                    }
                }
            }
        }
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

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    // 1.9.96：原来这里对 .onnx 加了 noCompress，理由是"压了会被解压到临时目录"。
    // 实际加载路径是 assets.open() → 复制到 filesDir → 从文件建 session
    // （OcrEngine.kt 的 model()），压缩存储只影响首次解包（三个模型共 15 MB，
    // 解压多花不到半秒），之后都读 filesDir。实测能省 1.26 MB，就让它压了。
    androidResources {
        noCompress += listOf()
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    // 1.9.96：让 .so 也参与压缩（extractNativeLibs=true）。
    // 默认不压是为了"从 APK 直接 mmap so、启动更快"，代价是 APK 里 37.5 MB 的
    // native 库原样躺着。实测 deflate 能压到 16 MB（省 21.4 MB），全花在安装时
    // 一次性解压上：APK 54.3 MB → 约 33 MB，设备上多占约 37 MB 解压副本。
    // 取舍是"下载小"对"装了以后占地"，离线侧载场景以前者为主。
    packaging {
        jniLibs {
            useLegacyPackaging = true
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

dependencies {
    // PaddleOCR（PP-OCRv4）走 ONNX Runtime 本地推理，模型放在 assets/ocr 里。
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.32.0")
}

