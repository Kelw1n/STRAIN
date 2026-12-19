package com.texasprogram.app.service

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.LocalDate
import kotlin.math.roundToInt

@Serializable
data class StepsDayRecord(
    val dayKey: String,
    val steps: Int,
    val distanceMeters: Double = 0.0
)

@Serializable
data class StepsSensorAnchor(
    val dayKey: String = "",
    val anchorRaw: Float = -1f,
    val lastRaw: Float = -1f,
    val baseSteps: Int = 0
)

data class StepsDayPoint(
    val dayKey: String,
    val date: LocalDate,
    val steps: Int,
    val distanceMeters: Double,
    val isToday: Boolean
)

enum class StepsStatus {
    UNAVAILABLE,
    NEEDS_PERMISSION,
    AUTHORIZED,
    DENIED
}

object StepsMath {
    const val DEFAULT_GOAL = 10_000
    const val MIN_GOAL = 1_000
    const val MAX_GOAL = 50_000
    val PRESET_GOALS = listOf(6_000, 8_000, 10_000, 12_000, 15_000)

    fun dayKey(date: LocalDate): String = date.toString()

    fun processSensorReading(
        totalSinceBoot: Float,
        todayKey: String,
        existingTodaySteps: Int,
        anchor: StepsSensorAnchor
    ): Pair<Int, StepsSensorAnchor> {
        val raw = totalSinceBoot.coerceAtLeast(0f)
        val safeExisting = existingTodaySteps.coerceAtLeast(0)
        if (anchor.dayKey != todayKey || anchor.anchorRaw < 0f) {
            val nextAnchor = StepsSensorAnchor(
                dayKey = todayKey,
                anchorRaw = raw,
                lastRaw = raw,
                baseSteps = safeExisting
            )
            return safeExisting to nextAnchor
        }
        if (raw < anchor.lastRaw) {
            // Перезагрузка телефона в тот же день: сохраняем шаги, накопленные до перезагрузки.
            val nextBase = safeExisting
            val today = nextBase + raw.toInt()
            val nextAnchor = StepsSensorAnchor(
                dayKey = todayKey,
                anchorRaw = 0f,
                lastRaw = raw,
                baseSteps = nextBase
            )
            return today to nextAnchor
        }
        val delta = (raw - anchor.anchorRaw).toInt().coerceAtLeast(0)
        val today = maxOf(safeExisting, anchor.baseSteps + delta)
        val nextAnchor = anchor.copy(lastRaw = raw)
        return today to nextAnchor
    }

    fun distanceKm(steps: Int, distanceMeters: Double = 0.0): Double {
        if (distanceMeters > 0.0) return distanceMeters / 1000.0
        return steps.coerceAtLeast(0) * 0.00074
    }

    fun estimatedKcal(steps: Int): Int = (steps.coerceAtLeast(0) * 0.04).roundToInt()

    fun formatSteps(steps: Int): String {
        val digits = steps.coerceAtLeast(0).toString()
        val out = StringBuilder(digits.length + digits.length / 3)
        for (i in digits.indices) {
            if (i > 0 && (digits.length - i) % 3 == 0) out.append(' ')
            out.append(digits[i])
        }
        return out.toString()
    }

    fun formatGoalShort(goal: Int): String {
        if (goal % 1_000 == 0) return L("${goal / 1_000}к")
        return formatSteps(goal)
    }

    fun formatKm(km: Double): String {
        val value = String.format(java.util.Locale.US, "%.1f", km.coerceAtLeast(0.0))
        return if (L10n.isEnglish) value else value.replace('.', ',')
    }

    fun streakDays(
        history: Map<String, StepsDayRecord>,
        goal: Int,
        today: LocalDate = LocalDate.now()
    ): Int {
        val safeGoal = goal.coerceAtLeast(1)
        val todaySteps = history[dayKey(today)]?.steps ?: 0
        val startOffset = if (todaySteps >= safeGoal) 0L else 1L
        var streak = 0
        for (offset in startOffset until startOffset + 365L) {
            val key = dayKey(today.minusDays(offset))
            if ((history[key]?.steps ?: 0) >= safeGoal) {
                streak++
            } else {
                break
            }
        }
        return streak
    }

    fun series(
        history: Map<String, StepsDayRecord>,
        days: Int,
        today: LocalDate = LocalDate.now()
    ): List<StepsDayPoint> {
        val safeDays = days.coerceAtLeast(1)
        val todayStr = dayKey(today)
        return (safeDays - 1 downTo 0).map { offset ->
            val date = today.minusDays(offset.toLong())
            val key = dayKey(date)
            val record = history[key]
            StepsDayPoint(
                dayKey = key,
                date = date,
                steps = record?.steps ?: 0,
                distanceMeters = record?.distanceMeters ?: 0.0,
                isToday = key == todayStr
            )
        }
    }

    fun pruneHistory(
        history: Map<String, StepsDayRecord>,
        today: LocalDate = LocalDate.now(),
        keepDays: Int = 180
    ): Map<String, StepsDayRecord> {
        val cutoffKey = dayKey(today.minusDays(keepDays.toLong()))
        return history.filterKeys { it >= cutoffKey }
    }
}

object StepsTracker : SensorEventListener {
    private const val PREFS_NAME = "strain_steps"
    private const val KEY_HISTORY = "history_json"
    private const val KEY_GOAL = "goal"
    private const val KEY_ANCHOR = "anchor_json"
    private const val KEY_ASKED = "asked_once"

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    var status by mutableStateOf(StepsStatus.NEEDS_PERMISSION)
        private set
    var history by mutableStateOf<Map<String, StepsDayRecord>>(emptyMap())
        private set
    var dailyGoal by mutableIntStateOf(StepsMath.DEFAULT_GOAL)
        private set
    var todaySteps by mutableIntStateOf(0)
        private set
    var todayKey by mutableStateOf(StepsMath.dayKey(LocalDate.now()))
        private set

    private var loaded = false
    private var registered = false
    private var anchor = StepsSensorAnchor()
    private var appContext: Context? = null

    val todayDistanceKm: Double
        get() {
            val rec = history[todayKey]
            return StepsMath.distanceKm(todaySteps, rec?.distanceMeters ?: 0.0)
        }

    val todayKcal: Int
        get() = StepsMath.estimatedKcal(todaySteps)

    val progress: Float
        get() = (todaySteps.toFloat() / dailyGoal.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f)

    val streakDays: Int
        get() = StepsMath.streakDays(history, dailyGoal, LocalDate.now())

    fun series(days: Int): List<StepsDayPoint> = StepsMath.series(history, days, LocalDate.now())

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun init(context: Context) {
        val app = context.applicationContext
        appContext = app
        val sp = prefs(app)
        if (!loaded) {
            loaded = true
            val savedGoal = sp.getInt(KEY_GOAL, StepsMath.DEFAULT_GOAL)
            dailyGoal = savedGoal.coerceIn(StepsMath.MIN_GOAL, StepsMath.MAX_GOAL)
            history = sp.getString(KEY_HISTORY, null)?.let { raw ->
                runCatching { json.decodeFromString<Map<String, StepsDayRecord>>(raw) }.getOrNull()
            }?.let { StepsMath.pruneHistory(it) } ?: emptyMap()
            anchor = sp.getString(KEY_ANCHOR, null)?.let { raw ->
                runCatching { json.decodeFromString<StepsSensorAnchor>(raw) }.getOrNull()
            } ?: StepsSensorAnchor()
        }
        todayKey = StepsMath.dayKey(LocalDate.now())
        todaySteps = history[todayKey]?.steps ?: 0
        status = resolveStatus(app, sp.getBoolean(KEY_ASKED, false))
    }

    private fun resolveStatus(context: Context, askedOnce: Boolean): StepsStatus {
        val manager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val sensor = manager?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sensor == null) return StepsStatus.UNAVAILABLE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED
            return when {
                granted -> StepsStatus.AUTHORIZED
                askedOnce -> StepsStatus.DENIED
                else -> StepsStatus.NEEDS_PERMISSION
            }
        }
        return StepsStatus.AUTHORIZED
    }

    fun startIfAuthorized(context: Context) {
        init(context)
        if (status != StepsStatus.AUTHORIZED) {
            stop(context)
            return
        }
        if (registered) return
        val app = context.applicationContext
        val manager = app.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        val sensor = manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return
        registered = manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI)
    }

    fun stop(context: Context) {
        if (!registered) return
        val manager = context.applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        manager?.unregisterListener(this)
        registered = false
    }

    fun onPermissionResult(context: Context, granted: Boolean) {
        val app = context.applicationContext
        prefs(app).edit().putBoolean(KEY_ASKED, true).apply()
        status = if (granted) StepsStatus.AUTHORIZED else StepsStatus.DENIED
        if (granted) startIfAuthorized(app)
    }

    fun setGoal(context: Context, goal: Int) {
        val clamped = goal.coerceIn(StepsMath.MIN_GOAL, StepsMath.MAX_GOAL)
        dailyGoal = clamped
        prefs(context.applicationContext).edit().putInt(KEY_GOAL, clamped).apply()
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event?.sensor?.type != Sensor.TYPE_STEP_COUNTER) return
        val raw = event.values.firstOrNull() ?: return
        val today = LocalDate.now()
        val key = StepsMath.dayKey(today)
        val existing = if (key == todayKey) todaySteps else (history[key]?.steps ?: 0)
        val (updatedSteps, nextAnchor) = StepsMath.processSensorReading(raw, key, existing, anchor)
        val changed = updatedSteps != todaySteps || key != todayKey || nextAnchor != anchor
        todayKey = key
        todaySteps = updatedSteps
        anchor = nextAnchor
        if (changed) {
            val updatedMap = StepsMath.pruneHistory(
                history + (key to StepsDayRecord(dayKey = key, steps = updatedSteps)),
                today = today
            )
            history = updatedMap
            appContext?.let { ctx ->
                prefs(ctx).edit()
                    .putString(KEY_HISTORY, json.encodeToString(updatedMap))
                    .putString(KEY_ANCHOR, json.encodeToString(nextAnchor))
                    .apply()
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
