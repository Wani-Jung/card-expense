import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 서명 키: 로컬은 android/key.properties, CI 는 환경변수(GitHub Secrets)에서 읽는다.
// 둘 다 없으면 debug 키로 서명한다. 업데이트 설치가 되려면 항상 같은 키여야 한다.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun signingValue(prop: String, env: String): String? =
    keyProps.getProperty(prop) ?: System.getenv(env)
val releaseStoreFile = signingValue("storeFile", "ANDROID_KEYSTORE_PATH")

android {
    namespace = "com.wani.card_expense"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.wani.card_expense"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 판은 하나(REQ-70, 2.1.0): 예전 public(일반판)·full(전용판) flavor 를 합쳤다. 문자 권한은 main 매니페스트.
    // 같은 applicationId·서명키라 예전 두 판 어느 쪽 위에도 덮어 설치되고 데이터가 유지된다.
    // 앱 문자열 리소스는 한국어·영어만 (라이브러리가 넣는 다른 언어 번역 제외, REQ-47)
    androidResources {
        localeFilters += listOf("ko", "en")
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (releaseStoreFile != null) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// release APK 는 휴대폰용 ABI 2개(arm64-v8a, armeabi-v7a)만. CI 의 flutter --target-platform 은 Flutter 라이브러리만
// 거르므로 ML Kit 같은 플러그인 네이티브 라이브러리의 x86_64 도 여기서 뺀다. debug(에뮬레이터)는 그대로.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.add("lib/x86_64/**")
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
    // 미분류 7일 알림: 평일 오후 5시 확인, 재부팅 후에도 유지
    implementation("androidx.work:work-runtime:2.10.1")
    // 스토어판 '버전 정보' → Play 인앱 업데이트 (REQ-64, 누를 때만)
    implementation("com.google.android.play:app-update:2.1.0")
    // 실험실 > 영수증 서명 보내기 (2.2.0): Play 서비스 문서 스캐너 — 테두리 자동 자르기·반듯하게, 갤러리 사진도. 카메라 권한 필요 없음
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
    // 스캐너 모듈이 없으면 먼저 내려받기 (ModuleInstall, 2.2.2)
    implementation("com.google.android.gms:play-services-base:18.5.0")
    // 영수증 PDF 를 메일 앱에 넘길 FileProvider
    implementation("androidx.core:core-ktx:1.13.1")
    testImplementation("junit:junit:4.13.2")
}
