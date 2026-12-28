package com.texasprogram.app.service

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.texasprogram.app.MainActivity
import com.texasprogram.app.R

/// Таймер отдыха между подходами.
///
/// Один на процесс: его видят и экран, и кнопки уведомления. Считает не тики,
/// а разницу до сохранённого момента окончания — свёрнутое приложение
/// не теряет секунды, а выгруженное поднимает отдых из настроек.
/// Сигнал в конце ставится будильником, потому что в фоне код не выполняется.
///
/// Отсчёт в шторке — обычное уведомление с системным обратным секундомером,
/// как «остров» отдыха в iOS-версии. Без фоновой службы и без своей разметки:
/// именно такие уведомления оболочки поднимали в «остров» и роняли приложение.
/// Каждый вызов системы обёрнут — ошибка уведомления не трогает таймер.
class RestTimer private constructor(context: Context) {

    companion object {
        val presets = listOf(180L, 300L, 600L)

        const val CHANNEL_DONE = "rest.done"
        const val CHANNEL_LIVE = "rest.live"
        const val DONE_ID = 4202
        const val LIVE_ID = 4203
        const val ACTION_FINISHED = "com.texasprogram.app.REST_FINISHED"
        const val ACTION_MINUS = "com.texasprogram.app.REST_MINUS"
        const val ACTION_PLUS = "com.texasprogram.app.REST_PLUS"
        const val ACTION_SKIP = "com.texasprogram.app.REST_SKIP"

        @Volatile
        private var instance: RestTimer? = null

        fun get(context: Context): RestTimer =
            instance ?: synchronized(this) {
                instance ?: RestTimer(context.applicationContext).also { instance = it }
            }
    }

    private val context: Context = context.applicationContext
    private val prefs = this.context.getSharedPreferences("strain.rest", Context.MODE_PRIVATE)

    var endsAtMillis by mutableLongStateOf(0L)
        private set
    var totalSeconds by mutableLongStateOf(0L)
        private set
    var nowMillis by mutableLongStateOf(System.currentTimeMillis())
        private set
    var startedAtMillis by mutableLongStateOf(0L)
        private set
    var exerciseName by mutableStateOf<String?>(null)
        private set
    var setDetails by mutableStateOf<String?>(null)
        private set
    var completedSets by mutableIntStateOf(0)
        private set
    var totalSets by mutableIntStateOf(0)
        private set

    /// Показывать ли отсчёт в шторке. Выключается в настройках.
    var liveNotification by mutableStateOf(prefs.getBoolean("live", true))
        private set

    /// Отсчёт 3-2-1 и сигнал конца отдыха. Выключается в настройках, как на iOS.
    var soundEnabled by mutableStateOf(prefs.getBoolean("sound", true))
        private set

    private var toneGenerator: android.media.ToneGenerator? = null
    private var sourceSet: String? = null
    private var lastBeepSecond: Long = -1L

    init {
        restore()
    }

    val isRunning: Boolean get() = endsAtMillis > 0

    val remainingSeconds: Long
        get() = if (!isRunning) 0 else ((endsAtMillis - nowMillis).coerceAtLeast(0) + 999) / 1000

    val elapsedSeconds: Long
        get() = if (!isRunning || startedAtMillis <= 0L) 0 else ((nowMillis - startedAtMillis) / 1000).coerceAtLeast(0)

    val elapsedText: String
        get() = String.format(java.util.Locale.US, "%d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)

    val progress: Float
        get() = if (totalSeconds <= 0) 0f
        else (1f - remainingSeconds.toFloat() / totalSeconds.toFloat()).coerceIn(0f, 1f)

    val remainingText: String
        get() = String.format(java.util.Locale.US, "%d:%02d", remainingSeconds / 60, remainingSeconds % 60)

    fun start(
        seconds: Long,
        exerciseName: String? = null,
        setDetails: String? = null,
        completedSets: Int = 0,
        totalSets: Int = 0,
        sourceSet: String? = null
    ) {
        if (seconds <= 0) {
            stop()
            return
        }
        runCatching { NotificationManagerCompat.from(context).cancel(DONE_ID) }
        totalSeconds = seconds
        val now = System.currentTimeMillis()
        endsAtMillis = now + seconds * 1000
        nowMillis = now
        startedAtMillis = now
        this.exerciseName = exerciseName
        this.setDetails = setDetails
        this.completedSets = completedSets
        this.totalSets = totalSets
        this.sourceSet = sourceSet
        lastBeepSecond = -1L
        ensureChannels()
        scheduleAlarm()
        persist()
        showLive()
    }

    fun add(extraSeconds: Long) {
        if (!isRunning) return
        nowMillis = System.currentTimeMillis()
        if (endsAtMillis <= nowMillis) return
        val updated = endsAtMillis + extraSeconds * 1000L
        if (updated <= nowMillis) {
            stop()
            return
        }
        endsAtMillis = updated
        totalSeconds = maxOf(remainingSeconds, totalSeconds + extraSeconds)
        lastBeepSecond = -1L
        scheduleAlarm()
        persist()
        showLive()
    }

    // Refresh the running notification without changing the alarm deadline.
    fun syncSets(exercise: ActiveExerciseState) {
        if (endsAtMillis <= System.currentTimeMillis()) return
        val source = exercise.sets.firstOrNull { it.isDone && sourceSet == "${exercise.key}|${it.index}" } ?: return
        val details = "${com.texasprogram.app.model.formatWeight(source.weight)} кг × ${source.reps}"
        if (details == setDetails && completedSets == exercise.doneCount && totalSets == exercise.sets.size) return
        setDetails = details
        completedSets = exercise.doneCount
        totalSets = exercise.sets.size
        persist()
        showLive()
    }

    fun stopIfStartedBy(key: String, index: Int) {
        if (isRunning && sourceSet == "$key|$index") stop()
    }

    fun stop() {
        sourceSet = null
        endsAtMillis = 0
        totalSeconds = 0
        startedAtMillis = 0
        exerciseName = null
        setDetails = null
        completedSets = 0
        totalSets = 0
        lastBeepSecond = -1L
        runCatching { toneGenerator?.release() }
        toneGenerator = null
        cancelAlarm()
        persist()
        cancelLive()
    }

    fun updateSound(enabled: Boolean) {
        soundEnabled = enabled
        runCatching { prefs.edit().putBoolean("sound", enabled).apply() }
    }

    fun updateLiveNotification(enabled: Boolean) {
        liveNotification = enabled
        runCatching { prefs.edit().putBoolean("live", enabled).apply() }
        if (enabled) showLive() else cancelLive()
    }

    /// Дёргается раз в секунду из интерфейса и при возврате из фона.
    fun tick() {
        nowMillis = System.currentTimeMillis()
        if (isRunning) {
            val rem = remainingSeconds
            if (rem in 1..3 && rem != lastBeepSecond) {
                lastBeepSecond = rem
                playCountdownBeep()
                vibrate(45)
            }
            if (nowMillis >= endsAtMillis) {
                // Если таймер истёк в фоне раньше чем 2,5 секунды назад, уведомление
                // уже отыграло — не звеним с опозданием при возврате в приложение.
                if (nowMillis - endsAtMillis < 2_500L) {
                    playFinishTone()
                    vibrate(300)
                }
                stop()
            }
        }
    }

    // При холодном запуске истёкший таймер уже не виден в UI. Сохранённый срок
    // остаётся до обработки будильника. Пропуск и обычный tick обнуляют его.
    fun finishedInBackground(): Boolean {
        val deadline = prefs.getLong("endsAt", 0L)
        if (deadline <= 0L || System.currentTimeMillis() < deadline) return false
        stop()
        return true
    }

    // MARK: - Сохранение

    private fun persist() {
        runCatching {
            prefs.edit()
                .putLong("endsAt", endsAtMillis)
                .putLong("total", totalSeconds)
                .putLong("startedAt", startedAtMillis)
                .putString("sourceSet", sourceSet)
                .putString("exercise", exerciseName)
                .putString("details", setDetails)
                .putInt("done", completedSets)
                .putInt("sets", totalSets)
                .apply()
        }
    }

    private fun restore() {
        val ends = prefs.getLong("endsAt", 0L)
        if (ends <= System.currentTimeMillis()) return
        endsAtMillis = ends
        totalSeconds = prefs.getLong("total", 0L)
        startedAtMillis = prefs.getLong("startedAt", 0L)
        sourceSet = prefs.getString("sourceSet", null)
        exerciseName = prefs.getString("exercise", null)
        setDetails = prefs.getString("details", null)
        completedSets = prefs.getInt("done", 0)
        totalSets = prefs.getInt("sets", 0)
        nowMillis = System.currentTimeMillis()
    }

    // MARK: - Отсчёт в шторке

    private fun actionIntent(action: String, code: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        code,
        Intent(context, RestActionReceiver::class.java).setAction(action),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    private fun showLive() {
        if (!liveNotification || !isRunning) return
        runCatching {
            ensureChannels()
            val name = L(exerciseName?.takeIf { it.isNotBlank() } ?: "Отдых между подходами")
            val line = buildString {
                if (totalSets > 0) append(L("Подход ${(completedSets + 1).coerceAtMost(totalSets)} из $totalSets"))
                setDetails?.takeIf { it.isNotBlank() }?.let {
                    if (isNotEmpty()) append(" · ")
                    append(L("было ${L(it)}"))
                }
            }
            val open = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val builder = NotificationCompat.Builder(context, CHANNEL_LIVE)
                .setSmallIcon(R.drawable.ic_stat_rest)
                .setColor(0xFFFF6029.toInt())
                .setContentTitle(name)
                .setContentText(line.ifEmpty { L("Отдых") })
                .setSubText(L("Отдых"))
                .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setShowWhen(true)
                .setWhen(endsAtMillis)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                // Не висит после конца, даже если будильник опоздал.
                .setTimeoutAfter((endsAtMillis - System.currentTimeMillis()).coerceAtLeast(1000L) + 3000L)
                .setContentIntent(open)
                .addAction(0, if (L10n.isEnglish) "−15 s" else "−15 с", actionIntent(ACTION_MINUS, 11))
                .addAction(0, if (L10n.isEnglish) "+15 s" else "+15 с", actionIntent(ACTION_PLUS, 12))
                .addAction(0, L("Пропустить"), actionIntent(ACTION_SKIP, 13))
            exerciseName?.let { ExerciseArt.cached(it) }?.let { builder.setLargeIcon(it) }
            val notification: Notification = builder.build()
            // Уведомления запрещены — часть прошивок бросает исключение; отдых
            // при этом идёт дальше на экране, приложение не падает.
            context.postNotification(LIVE_ID, notification)
        }
    }

    private fun cancelLive() {
        runCatching { NotificationManagerCompat.from(context).cancel(LIVE_ID) }
    }

    private fun playCountdownBeep() {
        if (!soundEnabled) return
        try {
            if (toneGenerator == null) {
                toneGenerator = android.media.ToneGenerator(android.media.AudioManager.STREAM_NOTIFICATION, 80)
            }
            toneGenerator?.startTone(android.media.ToneGenerator.TONE_PROP_BEEP, 100)
        } catch (_: Exception) {}
    }

    private fun playFinishTone() {
        if (!soundEnabled) return
        try {
            if (toneGenerator == null) {
                toneGenerator = android.media.ToneGenerator(android.media.AudioManager.STREAM_NOTIFICATION, 90)
            }
            // stop() вызывается сразу после старта звука. Генератор освобождаем после сигнала.
            val finishing = toneGenerator ?: return
            finishing.startTone(android.media.ToneGenerator.TONE_PROP_PROMPT, 350)
            toneGenerator = null
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                runCatching { finishing.release() }
            }, 400L)
        } catch (_: Exception) {}
    }

    private fun vibrate(durationMillis: Long) {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? android.os.VibratorManager
                manager?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(Context.VIBRATOR_SERVICE) as? android.os.Vibrator
            }
            vibrator?.vibrate(android.os.VibrationEffect.createOneShot(durationMillis, android.os.VibrationEffect.DEFAULT_AMPLITUDE))
        } catch (_: Exception) {}
    }

    private fun ensureChannels() {
        runCatching {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_DONE, L("Отдых закончен"), NotificationManager.IMPORTANCE_HIGH)
            )
            // Тихий канал: отсчёт не звенит и не всплывает поверх экрана.
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_LIVE, L("Отсчёт отдыха"), NotificationManager.IMPORTANCE_LOW).apply {
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                }
            )
        }
    }

    // MARK: - Будильник на окончание

    private fun alarmIntent(): PendingIntent = PendingIntent.getBroadcast(
        context,
        1,
        Intent(context, RestFinishedReceiver::class.java).setAction(ACTION_FINISHED),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    /// С Android 12 точный будильник требует особого разрешения, а при targetSdk 33+
    /// его больше не выдают при установке. Вызов без разрешения бросает
    /// SecurityException — именно это роняло приложение на тапе по кружку подхода.
    /// Поэтому сначала спрашиваем систему, а если нельзя — ставим неточный.
    private fun scheduleAlarm() {
        val manager = context.getSystemService(AlarmManager::class.java) ?: return
        val trigger = SystemClock.elapsedRealtime() + maxOf(0L, endsAtMillis - System.currentTimeMillis()) + 1200L
        val intent = alarmIntent()
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
        try {
            if (exact) {
                manager.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
            } else {
                // Неточный может опоздать на минуту, но это лучше падения:
                // сам отсчёт в приложении идёт по часам и не зависит от будильника.
                manager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
            }
        } catch (_: SecurityException) {
            runCatching {
                manager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
            }
        }
    }

    private fun cancelAlarm() {
        runCatching { context.getSystemService(AlarmManager::class.java)?.cancel(alarmIntent()) }
    }
}

/// Кнопки отсчёта в шторке: −15 с, +15 с и «Пропустить».
class RestActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        runCatching {
            val timer = RestTimer.get(context)
            when (intent.action) {
                RestTimer.ACTION_MINUS -> timer.add(-15)
                RestTimer.ACTION_PLUS -> timer.add(15)
                RestTimer.ACTION_SKIP -> timer.stop()
            }
        }
    }
}

/// Срабатывает в момент окончания отдыха, даже если приложение свёрнуто.
class RestFinishedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val timer = RestTimer.get(context)
        if (!timer.finishedInBackground()) return
        val sound = timer.soundEnabled
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        runCatching {
            manager.createNotificationChannel(
                NotificationChannel(RestTimer.CHANNEL_DONE, L("Отдых закончен"), NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val builder = NotificationCompat.Builder(context, RestTimer.CHANNEL_DONE)
            .setSmallIcon(R.drawable.ic_stat_rest)
            .setColor(0xFFFF6029.toInt())
            .setContentTitle(L("Отдых закончен"))
            .setContentText(L("Пора к следующему подходу."))
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    0,
                    Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
            )
        if (sound) builder.setDefaults(NotificationCompat.DEFAULT_ALL) else builder.setSilent(true)
        context.postNotification(RestTimer.DONE_ID, builder.build())
    }
}
