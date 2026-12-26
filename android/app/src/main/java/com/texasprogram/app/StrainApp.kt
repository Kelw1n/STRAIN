package com.texasprogram.app

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import coil.disk.DiskCache
import coil.memory.MemoryCache
import com.texasprogram.app.service.L10n
import com.texasprogram.app.service.SocialService
import okhttp3.OkHttpClient

/// Один загрузчик фото на всё приложение: плавное проявление, кэш в памяти
/// и на диске, экономный формат пикселей — меньше памяти, меньше пауз сборщика
/// мусора при прокрутке ленты.
class StrainApp : Application(), ImageLoaderFactory {
    override fun onCreate() {
        super.onCreate()
        com.texasprogram.app.ui.PosterFonts.load(resources)
        // Язык нужен до первого экрана и до напоминаний, которые приходят без него.
        L10n.init(this)
        // Словарь читается в фоне: первый экран на английском не ждёт разбора 2,5 тыс. фраз.
        if (L10n.isEnglish) Thread { L10n.tr("Сегодня") }.start()
    }

    override fun newImageLoader(): ImageLoader = ImageLoader.Builder(this)
        .okHttpClient {
            OkHttpClient.Builder()
                .addInterceptor { chain ->
                    val request = chain.request()
                    val url = request.url.toString()
                    val token = SocialService.token
                    // Токен отправляем строго на свой сервер STRAIN (для приватных фото переписок и превью кружков).
                    val authed = if (token != null && url.startsWith(SocialService.serverUrl + "/v2/")) {
                        request.newBuilder().header("Authorization", "Bearer $token").build()
                    } else request
                    chain.proceed(authed)
                }
                .build()
        }
        .crossfade(160)
        // Фото — JPEG без прозрачности: 2 байта на пиксель вместо 4.
        .allowRgb565(true)
        .memoryCache { MemoryCache.Builder(this).maxSizePercent(0.2).build() }
        .diskCache {
            DiskCache.Builder()
                .directory(cacheDir.resolve("images"))
                .maxSizeBytes(200L * 1024 * 1024)
                .build()
        }
        // Адрес фото никогда не меняется: снимок с диска не перепроверяем у сервера.
        .respectCacheHeaders(false)
        .build()
}
