package com.texasprogram.app.service

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import com.texasprogram.app.MainActivity
import com.texasprogram.app.R
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import kotlin.math.roundToInt

// Чистая логика вечернего напоминания о шагах (покрыта юнит-тестами).
object StepsReminderLogic {
    const val DEFAULT_HOUR = 19
    const val DEFAULT_MINUTE = 30
    val PRESET_TIMES = listOf(18 to 30, 19 to 30, 20 to 30, 21 to 0)

    fun remainingSteps(todaySteps: Int, goal: Int): Int =
        (goal.coerceAtLeast(1) - todaySteps.coerceAtLeast(0)).coerceAtLeast(0)

    fun shouldNotify(enabled: Boolean, todaySteps: Int, goal: Int): Boolean =
        enabled && remainingSteps(todaySteps, goal) > 0

    fun estimatedWalkMinutes(remaining: Int): Int =
        maxOf(1, (remaining.coerceAtLeast(1) / 100.0).roundToInt())

    fun notificationBody(todaySteps: Int, goal: Int): String {
        val rem = remainingSteps(todaySteps, goal).coerceAtLeast(1)
        val mins = estimatedWalkMinutes(rem)
        return "До цели осталось ${StepsMath.formatSteps(rem)} ${RuPlural.word(rem, "шаг", "шага", "шагов")} — ~$mins мин прогулки"
    }

    fun formatTime(hour: Int, minute: Int): String =
        String.format(java.util.Locale.US, "%02d:%02d", hour.coerceIn(0, 23), minute.coerceIn(0, 59))

    fun nextOccurrence(hour: Int, minute: Int, now: LocalDateTime = LocalDateTime.now()): LocalDateTime {
        val target = LocalDateTime.of(now.toLocalDate(), LocalTime.of(hour.coerceIn(0, 23), minute.coerceIn(0, 59)))
        return if (target.isAfter(now)) target else target.plusDays(1)
    }
}

object StepsReminders {
    const val CHANNEL = "steps-evening-reminder"
    private const val ACTION = "com.texasprogram.app.STEPS_REMINDER"
    private const val PREFS_NAME = "strain_steps"
    private const val KEY_ENABLED = "reminder_enabled"
    private const val KEY_HOUR = "reminder_hour"
    private const val KEY_MINUTE = "reminder_minute"
    private const val REQUEST_CODE = 6950
    private const val NOTIFICATION_ID = 4950

    var enabled by mutableStateOf(false)
        private set
    var hour by mutableIntStateOf(StepsReminderLogic.DEFAULT_HOUR)
        private set
    var minute by mutableIntStateOf(StepsReminderLogic.DEFAULT_MINUTE)
        private set

    private var loaded = false

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun init(context: Context) {
        if (loaded) return
        loaded = true
        val sp = prefs(context)
        enabled = sp.getBoolean(KEY_ENABLED, false)
        hour = sp.getInt(KEY_HOUR, StepsReminderLogic.DEFAULT_HOUR).coerceIn(0, 23)
        minute = sp.getInt(KEY_MINUTE, StepsReminderLogic.DEFAULT_MINUTE).coerceIn(0, 59)
    }

    fun setEnabled(context: Context, value: Boolean) {
        init(context)
        enabled = value
        prefs(context).edit().putBoolean(KEY_ENABLED, value).apply()
        if (value) reschedule(context) else cancel(context)
    }

    fun setTime(context: Context, newHour: Int, newMinute: Int) {
        init(context)
        hour = newHour.coerceIn(0, 23)
        minute = newMinute.coerceIn(0, 59)
        prefs(context).edit()
            .putInt(KEY_HOUR, hour)
            .putInt(KEY_MINUTE, minute)
            .apply()
        if (enabled) reschedule(context)
    }

    fun shiftMinutes(context: Context, deltaMinutes: Int) {
        init(context)
        val total = ((hour * 60 + minute + deltaMinutes) % (24 * 60) + (24 * 60)) % (24 * 60)
        setTime(context, total / 60, total % 60)
    }

    fun reschedule(context: Context) {
        init(context)
        val manager = context.getSystemService(AlarmManager::class.java) ?: return
        val pi = pendingIntent(context)
        manager.cancel(pi)
        if (!enabled) return
        runCatching {
            val at = StepsReminderLogic.nextOccurrence(hour, minute)
            manager.setRepeating(
                AlarmManager.RTC_WAKEUP,
                at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(),
                AlarmManager.INTERVAL_DAY,
                pi
            )
        }
    }

    fun cancel(context: Context) {
        val manager = context.getSystemService(AlarmManager::class.java) ?: return
        manager.cancel(pendingIntent(context))
    }

    private fun pendingIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            Intent(context, StepsReminderReceiver::class.java).setAction(ACTION),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

    internal fun showNotification(context: Context, body: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val channel = NotificationChannel(
            CHANNEL,
            L("Вечернее напоминание о шагах"),
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_rest)
            .setContentTitle(L("Шаги за день"))
            .setContentText(L(body))
            .setStyle(NotificationCompat.BigTextStyle().bigText(L(body)))
            .setSilent(true)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    0,
                    Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
            )
            .build()
        context.postNotification(NOTIFICATION_ID, notification)
    }
}

class StepsReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        StepsReminders.init(context)
        StepsTracker.init(context)
        if (!StepsReminderLogic.shouldNotify(StepsReminders.enabled, StepsTracker.todaySteps, StepsTracker.dailyGoal)) {
            return
        }
        val body = StepsReminderLogic.notificationBody(StepsTracker.todaySteps, StepsTracker.dailyGoal)
        StepsReminders.showNotification(context, body)
    }
}
