plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

val rustore = providers.gradleProperty("rustore").orNull == "true"

android {
    if (rustore) {
        for (variant in listOf("debug", "release")) {
            sourceSets.getByName(variant) {
                manifest.srcFile("src/rustore/AndroidManifest.xml")
                res.srcDir("src/rustore/res")
                assets.srcDir("src/rustore/assets")
            }
        }
    }
    // Анализ кода: отчёт текстом в лог CI, сборку он не останавливает.
    lint {
        abortOnError = false
        checkReleaseBuilds = false
        textReport = true
        textOutput = file("build/reports/lint.txt")
    }
    namespace = "com.texasprogram.app"
    compileSdk = 35

    defaultConfig {
        val preview = providers.gradleProperty("strainPreview").orNull == "true"
        require(!rustore || !preview) { "RuStore requires the production package" }
        buildConfigField("boolean", "RUSTORE", rustore.toString())
        applicationId = if (preview) "com.texasprogram.app.preview" else "com.texasprogram.app"
        manifestPlaceholders["strainAppLabel"] = if (preview) "STRAIN Preview" else "@string/app_name"
        manifestPlaceholders["strainScheme"] = if (preview) "strain-preview" else "strain"
        minSdk = 26
        targetSdk = 35
        // Номер сборки задаёт CI и увеличивает с каждой сборкой: по нему приложение
        // понимает, что вышла новая версия, и предлагает обновиться. Локально — 25.
        versionCode = System.getenv("STRAIN_VERSION_CODE")?.toIntOrNull() ?: 25
        versionName = System.getenv("STRAIN_VERSION_NAME") ?: "3.0.0"
    }

    // Постоянный ключ подписи из секретов CI. Без одного и того же ключа Android
    // не ставит новую версию поверх старой: приходилось удалять приложение,
    // а вместе с ним пропадали профили. Ключа нет (локальная сборка) — отладочный.
    val keystorePath = System.getenv("STRAIN_KEYSTORE_PATH")
    val keystorePassword = System.getenv("STRAIN_KEYSTORE_PASSWORD")
    val hasReleaseKey = !keystorePath.isNullOrBlank() && !keystorePassword.isNullOrBlank() && file(keystorePath).exists()
    signingConfigs {
        if (hasReleaseKey) {
            create("strain") {
                storeFile = file(keystorePath!!)
                storePassword = keystorePassword
                keyAlias = "strain"
                keyPassword = keystorePassword
            }
        }
    }

    buildTypes {
        // Ставим release: debug-сборка Compose заметно тормозит — без R8 код не
        // оптимизирован, а отладочный режим мешает ART компилировать заранее.
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = when {
                hasReleaseKey -> signingConfigs.getByName("strain")
                rustore -> null
                else -> signingConfigs.getByName("debug")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
        // combinedClickable из Compose Foundation помечен экспериментальным.
        // Разрешаем его один раз здесь, чтобы не рассыпать аннотации по файлам.
        freeCompilerArgs += "-opt-in=androidx.compose.foundation.ExperimentalFoundationApi"
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }

    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

dependencies {
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    val composeBom = platform("androidx.compose:compose-bom:2024.10.01")
    implementation(composeBom)
    androidTestImplementation(composeBom)

    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")
    // Фото ленты: загрузка с кэшем на диске; поворот снимков по EXIF перед отправкой.
    implementation("io.coil-kt:coil-compose:2.7.0")
    implementation("io.coil-kt:coil-gif:2.7.0")
    implementation("androidx.media3:media3-exoplayer:1.4.1")
    implementation("androidx.media3:media3-transformer:1.4.1")
    implementation("androidx.media3:media3-effect:1.4.1")
    implementation("androidx.exifinterface:exifinterface:1.3.7")
    // Своя камера: селфи сохраняется зеркальным, как в превью, на любом телефоне.
    val cameraX = "1.4.1"
    implementation("androidx.camera:camera-camera2:$cameraX")
    implementation("androidx.camera:camera-lifecycle:$cameraX")
    implementation("androidx.camera:camera-view:$cameraX")
    implementation("androidx.camera:camera-video:$cameraX")
    // Готовые профили Compose компилируются при установке APK, а не во время
    // первых прокруток — иначе первые минуты интерфейс подтормаживает.
    implementation("androidx.profileinstaller:profileinstaller:1.4.1")
    implementation("androidx.core:core-splashscreen:1.0.1")

    testImplementation("junit:junit:4.13.2")
}

// Снимки экранов ленты и профиля для проверки вёрстки (workflow snapshots.yml):
// gradle -Psnapshots recordPaparazziDebug. В обычной сборке Paparazzi не подключается.
if (providers.gradleProperty("snapshots").isPresent) {
    apply(plugin = "app.cash.paparazzi")
    android.sourceSets.getByName("test").java.srcDir("src/snapshots/java")
    // -PsnapshotTheme=light — те же снимки в светлой теме.
    tasks.withType<Test>().configureEach {
        systemProperty("snapshotTheme", providers.gradleProperty("snapshotTheme").getOrElse("dark"))
        // -PsnapshotLanguage=en — те же снимки на английском.
        systemProperty("snapshotLanguage", providers.gradleProperty("snapshotLanguage").getOrElse("ru"))
    }
}
