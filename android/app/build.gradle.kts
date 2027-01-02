import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

fun loadKeyValues(filePath: String): Map<String, String> {
    val file = rootProject.file(filePath)
    if (!file.exists()) return emptyMap()
    val map = mutableMapOf<String, String>()
    file.readLines(Charsets.UTF_8).forEach { rawLine ->
        val line = rawLine.trim()
        if (line.isEmpty() || line.startsWith("#")) return@forEach
        val eqIdx = line.indexOf('=')
        if (eqIdx > 0) {
            val k = line.substring(0, eqIdx).trim()
            val v = line.substring(eqIdx + 1).trim().trim('"', '\'')
            map[k] = v
        }
    }
    return map
}

val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val parentEnvLocal = loadKeyValues("../.env.local")

fun resolveConfig(key: String, fallback: String): String {
    val envVal = System.getenv(key)?.trim()
    if (!envVal.isNullOrEmpty()) return envVal
    val propVal = localProps.getProperty(key)?.trim()
    if (!propVal.isNullOrEmpty()) return propVal
    val dotenvVal = parentEnvLocal[key]?.trim()
    if (!dotenvVal.isNullOrEmpty()) return dotenvVal
    return fallback
}

fun escapeBuildConfig(value: String): String =
    "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

val memoraServerBaseUrl = resolveConfig("MEMORA_SERVER_BASE_URL", "https://example.invalid")
val memoraAwsRegion = resolveConfig("MEMORA_AWS_REGION", "us-east-1")

val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")?.trim()
val keystorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
val keyAlias = System.getenv("ANDROID_KEY_ALIAS")
val keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
val hasReleaseSigning = !keystorePath.isNullOrEmpty() &&
    !keystorePassword.isNullOrEmpty() &&
    !keyAlias.isNullOrEmpty() &&
    !keyPassword.isNullOrEmpty() &&
    file(keystorePath).exists()

android {
    namespace = "com.timeeternal.memora"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.timeeternal.memora"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables {
            useSupportLibrary = true
        }

        buildConfigField("String", "MEMORA_SERVER_BASE_URL", escapeBuildConfig(memoraServerBaseUrl))
        buildConfigField("String", "MEMORA_AWS_REGION", escapeBuildConfig(memoraAwsRegion))
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystorePath!!)
                storePassword = keystorePassword
                this.keyAlias = keyAlias
                this.keyPassword = keyPassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
        debug {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2026.12.00")
    implementation(composeBom)
    androidTestImplementation(composeBom)

    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.navigation:navigation-compose:2.8.9")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.1")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    implementation("io.coil-kt.coil3:coil-compose:3.1.0")
    implementation("io.coil-kt.coil3:coil-network-okhttp:3.1.0")

    implementation("androidx.exifinterface:exifinterface:1.4.0")
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")

    testImplementation("junit:junit:4.13.2")
    debugImplementation("androidx.compose.ui:ui-tooling")
}
