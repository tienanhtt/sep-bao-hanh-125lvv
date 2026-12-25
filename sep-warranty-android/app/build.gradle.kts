import java.util.Properties

plugins {
  alias(libs.plugins.android.application)
  alias(libs.plugins.compose.compiler)
  alias(libs.plugins.kotlin.serialization)
  alias(libs.plugins.ksp)
}

val localProps = Properties().apply {
  val f = rootProject.file("local.properties")
  if (f.exists()) f.inputStream().use { load(it) }
}

fun propOrEmpty(key: String): String =
  (localProps.getProperty(key) ?: "").replace("\\", "\\\\").replace("\"", "\\\"")

android {
  namespace = "com.cps.sepwarranty"
  compileSdk = 35
  defaultConfig {
    applicationId = "com.cps.sepwarranty"
    minSdk = 26
    targetSdk = 35
    versionCode = 9
    versionName = "1.6.0"

    buildConfigField("String", "FIREBASE_PROJECT_ID", "\"${propOrEmpty("firebase.projectId")}\"")
    buildConfigField("String", "FIREBASE_WEB_API_KEY", "\"${propOrEmpty("firebase.webApiKey")}\"")
    buildConfigField("String", "FIREBASE_SYNC_EMAIL", "\"${propOrEmpty("firebase.syncEmail")}\"")
    buildConfigField("String", "FIREBASE_SYNC_PASSWORD", "\"${propOrEmpty("firebase.syncPassword")}\"")
    buildConfigField("String", "SHOP_DOC_ID", "\"CPS-HCM-Q09-125LVV\"")
  }

  buildTypes {
    release {
      isMinifyEnabled = false
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
    }
  }
  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }
  buildFeatures {
    compose = true
    aidl = false
    buildConfig = true
    shaders = false
  }

  packaging {
    resources {
      excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
  }
}

kotlin {
  jvmToolchain(17)
}

dependencies {
  val composeBom = platform(libs.androidx.compose.bom)
  implementation(composeBom)

  implementation(libs.androidx.core.ktx)
  implementation(libs.androidx.lifecycle.runtime.ktx)
  implementation(libs.androidx.activity.compose)
  implementation(libs.androidx.lifecycle.runtime.compose)
  implementation(libs.androidx.lifecycle.viewmodel.compose)

  implementation(libs.androidx.compose.ui)
  implementation(libs.androidx.compose.ui.tooling.preview)
  implementation(libs.androidx.compose.material3)
  implementation(libs.androidx.compose.material.icons.extended)
  debugImplementation(libs.androidx.compose.ui.tooling)

  // Room Database (offline cache + local notes + custom holidays)
  implementation(libs.androidx.room.runtime)
  implementation(libs.androidx.room.ktx)
  ksp(libs.androidx.room.compiler)

  // JSON Serialization (Firestore REST sync + JSON/ZIP backup)
  implementation(libs.kotlinx.serialization.json)

  testImplementation(libs.junit)
  testImplementation(libs.kotlinx.coroutines.test)
}
