import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// YouTube Data API v3 key: local.properties -> YT_API_KEY=..., or env var YT_API_KEY.
// It can also be pasted inside the app (Theme -> Settings), so the APK works without it.
val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val ytKey: String = (localProps.getProperty("YT_API_KEY") ?: System.getenv("YT_API_KEY") ?: "").trim()

android {
    namespace = "com.neotube.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.neotube.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 3
        versionName = "3.0"
        buildConfigField("String", "YT_API_KEY", "\"$ytKey\"")
    }

    // Optional fixed signing key (keeps the SHA-1 the same on every build, needed for Google login).
    // CI: repo secrets SIGNING_KEY_B64 + SIGNING_PASSWORD. Local: SIGNING_KEY_FILE + SIGNING_PASSWORD env vars.
    // Without them the normal debug key is used.
    val keyFile = System.getenv("SIGNING_KEY_FILE")?.let { file(it) }?.takeIf { it.exists() }
    val keyPass = System.getenv("SIGNING_PASSWORD")
    if (keyFile != null && !keyPass.isNullOrEmpty()) {
        signingConfigs.create("neo") {
            storeFile = keyFile
            storePassword = keyPass
            keyAlias = "neotube"
            keyPassword = keyPass
        }
    }
    val signing = signingConfigs.findByName("neo") ?: signingConfigs.getByName("debug")
    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signing
        }
        debug { signingConfig = signing }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    packaging {
        resources.excludes += setOf(
            "META-INF/{AL2.0,LGPL2.1}", "META-INF/DEPENDENCIES", "META-INF/LICENSE*",
            "META-INF/NOTICE*", "META-INF/*.kotlin_module", "META-INF/versions/9/previous-compilation-data.bin"
        )
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-process:2.8.7")

    val media3 = "1.5.1"
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-exoplayer-hls:$media3")
    implementation("androidx.media3:media3-exoplayer-dash:$media3")
    implementation("androidx.media3:media3-datasource-okhttp:$media3")
    implementation("androidx.media3:media3-session:$media3")
    implementation("androidx.media3:media3-ui:$media3")

    implementation("io.coil-kt:coil-compose:2.7.0")
    implementation("androidx.palette:palette-ktx:1.0.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.9.0")
    implementation("com.google.android.gms:play-services-auth:21.3.0")

    // Resolves playable stream URLs (custom player, background play, downloads).
    // Bump this version if YouTube changes something and playback stops working.
    val stubJar = providers.gradleProperty("newpipeStubJar").orNull
    if (stubJar != null) compileOnly(files(stubJar))
    else implementation("com.github.TeamNewPipe:NewPipeExtractor:v0.26.5")
}
