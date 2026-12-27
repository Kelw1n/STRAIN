package com.texasprogram.app.service

import android.app.*
import android.content.*
import android.net.Uri
import androidx.core.app.NotificationCompat
import com.texasprogram.app.MainActivity
import com.texasprogram.app.R
import java.io.File
import java.time.*
import java.time.temporal.TemporalAdjusters
import java.util.UUID

class WeeklyReminder : BroadcastReceiver() {
    companion object {
        private fun token(id: String) = UUID.nameUUIDFromBytes(id.toByteArray()).toString()
        fun prefs(ctx: Context, id: String) = ctx.getSharedPreferences("progress-" + token(id), Context.MODE_PRIVATE)
        fun gallery(ctx: Context, id: String) = File(ctx.noBackupFilesDir, "shape-" + token(id))
        fun schedule(ctx: Context, id: String) {
            val intent = Intent(ctx, WeeklyReminder::class.java).setData(Uri.parse("strain://weekly/" + token(id))).putExtra("id", id)
            val operation = PendingIntent.getBroadcast(ctx, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val alarms = ctx.getSystemService(AlarmManager::class.java) ?: return
            runCatching { alarms.cancel(operation) }
            if (!prefs(ctx, id).getBoolean("weekly", false)) return
            val now = ZonedDateTime.now()
            val sunday = now.with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY)).withHour(20).withMinute(0).withSecond(0).withNano(0)
            val next = if (sunday > now) sunday else sunday.plusWeeks(1)
            runCatching { alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), operation) }
        }
        fun delete(ctx: Context, id: String) {
            prefs(ctx, id).edit().clear().apply()
            schedule(ctx, id)
            gallery(ctx, id).deleteRecursively()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        if (!prefs(context, id).getBoolean("weekly", false)) return
        schedule(context, id)
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val channel = "weekly-review"
        nm.createNotificationChannel(NotificationChannel(channel, L("Итоги недели"), NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        runCatching {
            nm.notify(token(id), 32, NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_stat_rest).setContentTitle(L("Итоги недели"))
                .setContentText(L("Открой «Прогресс» и посмотри результаты недели."))
                .setContentIntent(open).setAutoCancel(true).build())
        }
    }
}
