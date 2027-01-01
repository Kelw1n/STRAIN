package com.texasprogram.app.service

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Rect
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.exifinterface.media.ExifInterface
import com.texasprogram.app.R
import java.io.File

/// Картинки упражнений — как в iOS-версии.
///
/// Стандартная подбирается по ключевым словам в названии, так её получают
/// и свои упражнения. Поверх можно поставить свою из галереи — она хранится
/// по названию, поэтому одна и та же во всех днях и неделях.
///
/// Декодирование — только в фоне (см. `ExerciseThumb`), готовые картинки
/// лежат в кэше: прокрутка списка не ждёт диска.
object ExerciseArt {
    /// Растёт при каждой смене своей картинки — миниатюры перечитываются.
    var revision by mutableIntStateOf(0)
        private set

    // Прямые ссылки на ресурсы, а не поиск по имени: иначе сжатие ресурсов
    // в release выбросило бы картинки как неиспользуемые.
    private val drawables = mapOf(
        "ab_wheel" to R.drawable.ex_ab_wheel,
        "bench" to R.drawable.ex_bench,
        "burpee" to R.drawable.ex_burpee,
        "cable_crossover" to R.drawable.ex_cable_crossover,
        "cable_kickback" to R.drawable.ex_cable_kickback,
        "cable_row" to R.drawable.ex_cable_row,
        "calf" to R.drawable.ex_calf,
        "chest_fly" to R.drawable.ex_chest_fly,
        "close_grip_bench" to R.drawable.ex_close_grip_bench,
        "crunch" to R.drawable.ex_crunch,
        "curl" to R.drawable.ex_curl,
        "db_bench_press" to R.drawable.ex_db_bench_press,
        "db_incline_fly" to R.drawable.ex_db_incline_fly,
        "db_incline_press" to R.drawable.ex_db_incline_press,
        "db_pullover" to R.drawable.ex_db_pullover,
        "deadlift" to R.drawable.ex_deadlift,
        "decline_bench_press" to R.drawable.ex_decline_bench_press,
        "dips" to R.drawable.ex_dips,
        "front_raise" to R.drawable.ex_front_raise,
        "front_squat" to R.drawable.ex_front_squat,
        "generic" to R.drawable.ex_generic,
        "goblet" to R.drawable.ex_goblet,
        "hanging_raise" to R.drawable.ex_hanging_raise,
        "hip_abduction" to R.drawable.ex_hip_abduction,
        "hip_adduction" to R.drawable.ex_hip_adduction,
        "hip_thrust" to R.drawable.ex_hip_thrust,
        "hyperext" to R.drawable.ex_hyperext,
        "incline" to R.drawable.ex_incline,
        "kettlebell_swing" to R.drawable.ex_kettlebell_swing,
        "lateral_raise" to R.drawable.ex_lateral_raise,
        "leg_curl" to R.drawable.ex_leg_curl,
        "leg_extension" to R.drawable.ex_leg_extension,
        "leg_press" to R.drawable.ex_leg_press,
        "lunge" to R.drawable.ex_lunge,
        "mountain_climber" to R.drawable.ex_mountain_climber,
        "nordic_curl" to R.drawable.ex_nordic_curl,
        "ohp" to R.drawable.ex_ohp,
        "plank" to R.drawable.ex_plank,
        "preacher_curl" to R.drawable.ex_preacher_curl,
        "pulldown" to R.drawable.ex_pulldown,
        "pullup" to R.drawable.ex_pullup,
        "pushdown" to R.drawable.ex_pushdown,
        "pushup" to R.drawable.ex_pushup,
        "rdl" to R.drawable.ex_rdl,
        "rear_delt_fly" to R.drawable.ex_rear_delt_fly,
        "row" to R.drawable.ex_row,
        "seated_press" to R.drawable.ex_seated_press,
        "shrug" to R.drawable.ex_shrug,
        "side_plank" to R.drawable.ex_side_plank,
        "skull_crusher" to R.drawable.ex_skull_crusher,
        "squat" to R.drawable.ex_squat,
        "step_up" to R.drawable.ex_step_up,
        "wrist_curl" to R.drawable.ex_wrist_curl
    )

    /// Правила по порядку: узкие раньше общих. «Тяга в наклоне» должна стать
    /// тягой раньше, чем «наклон» сделает её наклонным жимом.
    private val rules: List<Pair<String, (String) -> Boolean>> = listOf(
        "deadlift" to { t -> t == "тяга" },
        "ab_wheel" to { t -> t.contains("ролик") || t.contains("колес") || t.contains("ab wheel") },
        "wrist_curl" to { t -> t.contains("запяст") || (t.contains("предплеч") && t.contains("сгибани")) || t.contains("wrist") },
        "nordic_curl" to { t -> t.contains("нордическ") || t.contains("nordic") },
        "leg_extension" to { t -> t.contains("разгибани") && (t.contains(" ног") || t.contains("голен")) },
        "leg_curl" to { t -> t.contains("сгибани") && (t.contains(" ног") || t.contains("голен")) },
        "calf" to { t -> t.contains("носк") || t.contains("икр") },
        "skull_crusher" to { t -> t.contains("французск") || t.contains("skull") },
        "preacher_curl" to { t -> t.contains("скотт") || t.contains("preacher") },
        "pushdown" to { t -> t.contains("разгибани") && (t.contains("блок") || t.contains("рук") || t.contains("в тренажере") || t.contains("из-за головы")) },
        "curl" to { t -> t.contains("концентрирован") || (t.contains("сгибани") && (t.contains("рук") || t.contains("блок") || t.contains("гантел") || t.contains("штанг") || t.contains("бицепс"))) },
        "step_up" to { t -> t.contains("зашагиван") || t.contains("step up") || t.contains("step-up") },
        "kettlebell_swing" to { t -> (t.contains("мах") && t.contains("гир")) || t.contains("swing") },
        "mountain_climber" to { t -> t.contains("скалолаз") || t.contains("climber") },
        "burpee" to { t -> t.contains("берпи") || t.contains("burpee") },
        "side_plank" to { t -> (t.contains("боков") && t.contains("планк")) || t.contains("копенгагенск") || t.contains("side plank") },
        "hip_abduction" to { t -> (t.contains("разведен") && t.contains("ног")) || (t.contains("отведени") && t.contains("бедр")) || t.contains("abduction") },
        "hip_adduction" to { t -> (t.contains("сведен") && t.contains("ног")) || (t.contains("приведени") && t.contains("бедр")) || t.contains("adduction") },
        "cable_kickback" to { t -> t.contains("отведение ноги") || t.contains("между ног") || t.contains("кикбэк") || t.contains("kickback") || t.contains("pull through") || t.contains("протяжка на блоке") },
        "rear_delt_fly" to { t -> (t.contains("разведен") && t.contains("в наклон")) || t.contains("обратная бабочка") || (t.contains("задн") && t.contains("дельт")) || t.contains("к лицу") || t.contains("face pull") || t.contains("reverse pec") },
        "front_raise" to { t -> t.contains("перед собой") || t.contains("front raise") },
        "db_pullover" to { t -> t.contains("пуловер") || t.contains("pullover") },
        "cable_crossover" to { t -> (t.contains("кроссовер") && !t.contains("мах")) || (t.contains("сведен") && !t.contains("ног")) || (t.contains("бабочк") && !t.contains("обратн")) || t.contains("pec deck") },
        "db_incline_fly" to { t -> (t.contains("разведен") || t.contains("разводк")) && t.contains("на наклон") },
        "chest_fly" to { t -> (t.contains("разведен") && (t.contains("леж") || t.contains("груд") || t.contains("скам"))) || t.contains("разводк") },
        "ohp" to { t -> (t.startsWith("жим") && t.contains("стоя")) || t.contains("жим гантели стоя") },
        "front_squat" to { t -> t.contains("фронтальн") || t.contains("зерчер") },
        "goblet" to { t -> t.contains("гоблет") || (t.contains("присед") && (t.contains("гир") || t.contains("гантел") || t.contains("колодец"))) },
        "lunge" to { t -> t.contains("выпад") || t.contains("болгар") },
        "leg_press" to { t -> t.contains("жим ног") || t.contains("жим платформ") },
        "squat" to { t -> t.contains("присед") || t.contains("squat") },
        "rdl" to { t -> t.contains("румынск") || t.contains("прямых ног") || t.contains("гуд монинг") || t.contains("rdl") },
        "deadlift" to { t -> t.contains("станов") || t.contains("трэп") || t.contains("плинт") || t.contains("deadlift") },
        "hip_thrust" to { t -> t.contains("мост") || t.contains("ягодичн") || t.contains("thrust") },
        "hyperext" to { t -> t.contains("гиперэкстенз") || t.contains("glute ham") || t.contains("ghr") },
        "pullup" to { t -> t.contains("подтяг") || t.contains("pull-up") || t.contains("pullup") },
        "row" to { t -> t.contains("тяг") && t.contains("наклон") },
        "pulldown" to { t -> (t.contains("тяг") && (t.contains("верхн") || t.contains("вертикальн") || t.contains("хамер"))) || t.contains("pulldown") },
        "cable_row" to { t -> t.contains("тяг") && (t.contains("сидя") || t.contains("горизонтальн") || t.contains("блок")) },
        "row" to { t -> t.contains("тяг") || t.contains("row") },
        "dips" to { t -> t.contains("брусь") || t.contains("dips") },
        "ohp" to { t -> t.contains("отжиман") && t.contains("стойке") },
        "pushup" to { t -> t.contains("отжиман") || t.contains("push-up") },
        "seated_press" to { t -> t.contains("арнольд") },
        "decline_bench_press" to { t -> t.contains("жим") && t.contains("обратн") && t.contains("наклон") },
        "close_grip_bench" to { t -> t.contains("жим") && t.contains("узк") },
        "db_incline_press" to { t -> t.contains("жим") && t.contains("гантел") && t.contains("наклон") },
        "db_bench_press" to { t -> t.contains("жим") && t.contains("гантел") && t.contains("леж") },
        "incline" to { t -> t.contains("жим") && t.contains("наклон") },
        "bench" to { t -> t.contains("жим") && t.contains("леж") },
        "seated_press" to { t -> t.contains("жим") && (t.contains("сидя") || t.contains("гантел")) },
        "ohp" to { t -> t.contains("жим") && (t.contains("стоя") || t.contains("армейск") || t.contains("вертикальн") || t.contains("z-жим") || t.contains("гир") || t.contains("над голов")) },
        "bench" to { t -> t.contains("жим") || t.contains("bench") },
        "lateral_raise" to { t -> t.contains("мах") || t.contains("разведен") || t.contains("дельт") },
        "calf" to { t -> t.contains("носк") || t.contains("икр") || t.contains("голен") },
        "curl" to { t -> t.contains("бицепс") || t.contains("сгибание рук") || t.contains("молот") || t.contains("curl") },
        "pushdown" to { t -> t.contains("трицепс") || t.contains("разгибание рук") },
        "leg_curl" to { t -> t.contains("сгибание ног") },
        "leg_extension" to { t -> t.contains("разгибание ног") },
        "plank" to { t -> t.contains("планк") || t.contains("plank") },
        "hanging_raise" to { t -> t.contains("вис") || t.contains("подъем ног") },
        "crunch" to { t -> t.contains("скруч") || t.contains("пресс") || t.contains("кранч") || t.contains("молитв") || (t.contains("мертв") && t.contains("жук")) },
        "shrug" to { t -> t.contains("шраг") || t.contains("фермер") || t.contains("трапец") || t.contains("предплеч") || t.contains("шея") }
    )

    /// Ключ стандартной иллюстрации для названия упражнения.
    fun key(name: String): String {
        val text = name.trim().lowercase().replace('ё', 'е')
        return rules.firstOrNull { it.second(text) }?.first ?: "generic"
    }

    // Около 20 МБ: 512×512 ARGB_8888 3D-иконки весят по ~1 МБ каждая.
    // Лениво: подбор ключа по названию не должен тянуть за собой кэш картинок.
    private val cache by lazy {
        object : LruCache<String, Bitmap>(20 * 1024 * 1024) {
            override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
        }
    }

    private fun customFile(context: Context, name: String): File {
        val safe = name.lowercase().split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }.joinToString("_")
        return File(File(context.filesDir, "exercise_images"), (safe.ifEmpty { "exercise" }) + ".jpg")
    }

    fun hasCustomImage(context: Context, name: String): Boolean = customFile(context, name).exists()

    /// Уже готовая картинка — без диска. Нет в кэше — `null`, грузить через `load`.
    fun cached(name: String): Bitmap? = cache.get(cacheKey(name))

    private fun cacheKey(name: String): String = "$revision:$name"

    /// Своя картинка, если поставлена, иначе стандартная. Вызывать не в главном потоке.
    fun load(context: Context, name: String): Bitmap? {
        val key = cacheKey(name)
        cache.get(key)?.let { return it }
        val custom = customFile(context, name)
        val bitmap = (if (custom.exists()) {
            BitmapFactory.decodeFile(custom.path)
        } else null) ?: run {
            val id = drawables[key(name)] ?: drawables.getValue("generic")
            cache.get("res:$id") ?: BitmapFactory.decodeResource(context.resources, id)?.let { decoded ->
                val cleaned = stripLightBackdrop(decoded)
                cleaned.prepareToDraw()
                cache.put("res:$id", cleaned)
                cleaned
            }
        }
        bitmap?.let { cache.put(key, it) }
        return bitmap
    }

    /// Убирает светло-серый студийный фон со старых иллюстраций. Если углы уже прозрачные
    /// (готовый RGBA-арт), картинка возвращается как есть, сохраняя студийные блики.
    private fun stripLightBackdrop(source: Bitmap): Bitmap {
        val w = source.width
        val h = source.height
        if (w <= 0 || h <= 0) return source
        val argb = if (source.config == Bitmap.Config.ARGB_8888) source else source.copy(Bitmap.Config.ARGB_8888, true) ?: return source
        val pixels = IntArray(w * h)
        argb.getPixels(pixels, 0, w, 0, 0, w, h)
        val cornersTransparent =
            ((pixels[0] ushr 24) and 0xFF) < 10 &&
            ((pixels[w - 1] ushr 24) and 0xFF) < 10 &&
            ((pixels[(h - 1) * w] ushr 24) and 0xFF) < 10 &&
            ((pixels[h * w - 1] ushr 24) and 0xFF) < 10
        if (cornersTransparent) return argb
        for (i in pixels.indices) {
            val px = pixels[i]
            val a = (px ushr 24) and 0xFF
            if (a < 10) continue
            val r = (px ushr 16) and 0xFF
            val g = (px ushr 8) and 0xFF
            val b = px and 0xFF
            val hi = maxOf(r, g, b)
            val lo = minOf(r, g, b)
            if (hi > 188 && (hi - lo) < 24) {
                pixels[i] = 0
            } else if (hi > 170 && (hi - lo) < 22) {
                val factor = (188 - hi) / 18f
                val na = (a * factor).toInt().coerceIn(0, 255)
                pixels[i] = (na shl 24) or (r shl 16) or (g shl 8) or b
            }
        }
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        out.setPixels(pixels, 0, w, 0, 0, w, h)
        return out
    }

    /// Сохраняет свою картинку квадратом 480×480: больше на экране не нужно,
    /// а полноразмерное фото весило бы мегабайты. Вызывать не в главном потоке.
    fun setCustomImage(context: Context, name: String, uri: Uri): Boolean {
        val decoded = runCatching {
            // Сначала размеры, потом декодирование с уменьшением — не тянем в память 12 Мп.
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
            var sample = 1
            while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 480) sample *= 2
            context.contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
            }
        }.getOrNull() ?: return false
        val exif = runCatching { context.contentResolver.openInputStream(uri)?.use { ExifInterface(it) } }.getOrNull()
        val rotation = exif?.rotationDegrees?.toFloat() ?: 0f
        val flipped = exif?.isFlipped == true
        val source = if (rotation != 0f || flipped) {
            val matrix = Matrix().apply {
                if (flipped) postScale(-1f, 1f)
                if (rotation != 0f) postRotate(rotation)
            }
            Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        } else decoded
        val square = squareThumbnail(source, 480)
        val file = customFile(context, name)
        file.parentFile?.mkdirs()
        val temp = File.createTempFile("ex_", ".tmp", file.parentFile)
        val ok = runCatching {
            temp.outputStream().use { square.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            try {
                java.nio.file.Files.move(
                    temp.toPath(),
                    file.toPath(),
                    java.nio.file.StandardCopyOption.ATOMIC_MOVE,
                    java.nio.file.StandardCopyOption.REPLACE_EXISTING
                )
            } catch (_: java.nio.file.AtomicMoveNotSupportedException) {
                java.nio.file.Files.move(temp.toPath(), file.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
            }
        }.isSuccess
        temp.delete()
        if (ok) bumpRevision()
        return ok
    }

    fun removeCustomImage(context: Context, name: String) {
        runCatching { customFile(context, name).delete() }
        bumpRevision()
    }

    private fun bumpRevision() {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            revision++
        } else {
            Handler(Looper.getMainLooper()).post { revision++ }
        }
    }

    fun squareThumbnail(source: Bitmap, side: Int): Bitmap {
        val edge = minOf(source.width, source.height)
        val left = (source.width - edge) / 2
        val top = (source.height - edge) / 2
        val out = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        Canvas(out).drawBitmap(
            source,
            Rect(left, top, left + edge, top + edge),
            Rect(0, 0, side, side),
            android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG)
        )
        return out
    }
}
