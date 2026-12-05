plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "org.dtdgy.chess"
    compileSdk = 34

    defaultConfig {
        minSdk = 24
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    // Use the godot-lib AAR that matches your export template version
    // (download "godot-lib.<version>.template_release.aar" from the Godot downloads page
    // and put it in ./libs, or use the Maven artifact that matches your engine version).
    compileOnly(files("libs/godot-lib.template_release.aar"))
}
