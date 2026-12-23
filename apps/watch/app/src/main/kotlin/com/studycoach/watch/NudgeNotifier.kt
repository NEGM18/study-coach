package com.studycoach.watch

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/** The buzz with "Do you have 2 minutes?", and the quiet notification the check service needs. */
object NudgeNotifier {
    const val MONITOR_NOTIFICATION_ID = 1
    private const val NUDGE_NOTIFICATION_ID = 2
    private const val CHANNEL_NUDGE = "study_nudge"
    private const val CHANNEL_MONITOR = "nudge_monitor"
    private val VIBRATION = longArrayOf(0, 250, 150, 250)

    fun createChannels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val nudge = NotificationChannel(
            CHANNEL_NUDGE,
            context.getString(R.string.channel_nudge),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            enableVibration(true)
            vibrationPattern = VIBRATION
        }
        val monitor = NotificationChannel(
            CHANNEL_MONITOR,
            context.getString(R.string.channel_monitor),
            NotificationManager.IMPORTANCE_MIN,
        )
        manager.createNotificationChannels(listOf(nudge, monitor))
    }

    /** Shown while the check service runs (Android requires one). */
    fun monitorNotification(context: Context): Notification =
        NotificationCompat.Builder(context, CHANNEL_MONITOR)
            .setSmallIcon(R.drawable.ic_nudge)
            .setContentTitle(context.getString(R.string.monitor_title))
            .setContentText(context.getString(R.string.monitor_body))
            .setContentIntent(activityIntent(context, Intent(context, MainActivity::class.java), 10))
            .setOngoing(true)
            .setLocalOnly(true)
            .build()

    /** Buzz and ask. Yes opens the session on the phone; Not now snoozes. */
    fun showNudge(context: Context) {
        if (!canPost(context)) {
            return
        }
        val prompt = Intent(context, NudgeActivity::class.java)
        val yes = Intent(context, NudgeActivity::class.java).setAction(NudgeActivity.ACTION_ACCEPT)
        val notNow = Intent(context, NudgeActionReceiver::class.java).setAction(NudgeActionReceiver.ACTION_DECLINE)
        val notification = NotificationCompat.Builder(context, CHANNEL_NUDGE)
            .setSmallIcon(R.drawable.ic_nudge)
            .setContentTitle(context.getString(R.string.nudge_question))
            .setContentText(context.getString(R.string.nudge_body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVibrate(VIBRATION)
            .setAutoCancel(true)
            .setLocalOnly(true)
            .setContentIntent(activityIntent(context, prompt, 20))
            .addAction(0, context.getString(R.string.nudge_yes), activityIntent(context, yes, 21))
            .addAction(0, context.getString(R.string.nudge_not_now), broadcastIntent(context, notNow, 22))
            .build()
        NotificationManagerCompat.from(context).notify(NUDGE_NOTIFICATION_ID, notification)
    }

    fun cancelNudge(context: Context) {
        NotificationManagerCompat.from(context).cancel(NUDGE_NOTIFICATION_ID)
    }

    private fun canPost(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    private fun activityIntent(context: Context, intent: Intent, requestCode: Int): PendingIntent =
        PendingIntent.getActivity(context, requestCode, intent, FLAGS)

    private fun broadcastIntent(context: Context, intent: Intent, requestCode: Int): PendingIntent =
        PendingIntent.getBroadcast(context, requestCode, intent, FLAGS)

    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
}
