package com.texasprogram.app.service

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import com.texasprogram.app.MainActivity
import com.texasprogram.app.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/// Периодические фоновые уведомления о новых сообщениях и приглашениях в STRAIN
/// без Google Play Services / Firebase.
object SocialNotifier {
    const val CHANNEL = "social-updates"
    private const val PREFS = "social_notifier"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_MESSAGES = "last_messages"
    private const val KEY_INVITES = "last_invites"
    private const val ACTION = "com.texasprogram.app.SOCIAL_POLL"
    private const val REQUEST_CODE = 4201

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, true)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
        if (enabled) schedule(context) else cancel(context)
    }

    fun schedule(context: Context) {
        val app = context.applicationContext
        if (!isEnabled(app)) return
        SocialService.init(app)
        if (!SocialService.isSignedIn) return
        val manager = app.getSystemService(AlarmManager::class.java) ?: return
        runCatching {
            manager.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + 15 * 60_000L,
                AlarmManager.INTERVAL_HALF_HOUR,
                pendingIntent(app)
            )
        }
    }

    fun resetCounts(context: Context) {
        prefs(context).edit().putInt(KEY_MESSAGES, 0).putInt(KEY_INVITES, 0).apply()
    }

    fun cancel(context: Context) {
        val app = context.applicationContext
        val manager = app.getSystemService(AlarmManager::class.java) ?: return
        manager.cancel(pendingIntent(app))
    }

    private fun pendingIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            Intent(context, SocialPollReceiver::class.java).setAction(ACTION),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

    suspend fun checkAndNotify(context: Context, background: Boolean) {
        val app = context.applicationContext
        val hasToken = !app.getSharedPreferences("social", Context.MODE_PRIVATE).getString("token", null).isNullOrEmpty()
        if (!hasToken) return
        withContext(Dispatchers.Main) { SocialService.init(app) }
        if (!isEnabled(app) || !SocialService.isSignedIn) return
        val badges = runCatching { SocialService.fetchBadges(background = background) }.getOrNull() ?: return

        val store = prefs(app)
        val prevMessages = store.getInt(KEY_MESSAGES, 0)
        val prevInvites = store.getInt(KEY_INVITES, 0)

        if (badges.messages != prevMessages) {
            store.edit().putInt(KEY_MESSAGES, badges.messages).apply()
            if (badges.messages > prevMessages && background) {
                notify(
                    app,
                    id = 4101,
                    title = L("Новое сообщение в STRAIN"),
                    body = L("Непрочитанных сообщений:") + " ${badges.messages}"
                )
            }
        }

        if (badges.invites != prevInvites) {
            store.edit().putInt(KEY_INVITES, badges.invites).apply()
            if (badges.invites > prevInvites && background) {
                notify(
                    app,
                    id = 4102,
                    title = L("Совместная тренировка"),
                    body = L("Тебя позвали потренироваться вместе")
                )
            }
        }
    }

    private fun notify(context: Context, id: Int, title: String, body: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                L("Сообщения и приглашения"),
                NotificationManager.IMPORTANCE_DEFAULT
            )
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_rest)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    id,
                    Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
            )
            .build()
        context.postNotification(id, notification)
    }
}

class SocialPollReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val app = context.applicationContext
        CoroutineScope(Dispatchers.IO).launch {
            try {
                withTimeoutOrNull(8_000) { SocialNotifier.checkAndNotify(app, background = true) }
            } finally {
                pending.finish()
            }
        }
    }
}
