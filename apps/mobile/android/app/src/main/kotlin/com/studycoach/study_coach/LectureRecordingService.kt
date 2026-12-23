package com.studycoach.study_coach

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Keeps a lecture recording going with the screen off or the app in the
 * background. Android only lets a background app use the microphone while a
 * foreground service of the microphone type runs, and shows its notification
 * the whole time. The Flutter side starts it right before the mic opens and
 * stops it when the recording stops (channel "study_coach/lecture_recording").
 */
class LectureRecordingService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val channelName = intent?.getStringExtra(EXTRA_CHANNEL) ?: "Lecture recording"
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Study Coach"
        val body = intent?.getStringExtra(EXTRA_BODY) ?: ""
        try {
            val notification = buildNotification(channelName, title, body)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (error: Exception) {
            // Recording still works while the app is open.
            stopSelf()
            return START_NOT_STICKY
        }
        acquireWakeLock()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wakeLock?.let { lock -> if (lock.isHeld) lock.release() }
        wakeLock = null
        super.onDestroy()
    }

    /** Keeps the CPU awake so the encoder keeps writing with the screen off. */
    private fun acquireWakeLock() {
        if (wakeLock != null) return
        val power = getSystemService(POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
            setReferenceCounted(false)
            acquire(MAX_RECORDING_MS)
        }
    }

    private fun buildNotification(channelName: String, title: String, body: String): Notification {
        val openApp = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val tap = openApp?.let {
            PendingIntent.getActivity(
                this,
                0,
                it,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, channelName, NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        builder
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .setShowWhen(true)
            .setUsesChronometer(true)
        if (tap != null) builder.setContentIntent(tap)
        return builder.build()
    }

    companion object {
        const val METHOD_CHANNEL = "study_coach/lecture_recording"
        const val EXTRA_CHANNEL = "channel"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        private const val CHANNEL_ID = "lecture_recording"
        private const val NOTIFICATION_ID = 4107
        private const val WAKE_LOCK_TAG = "StudyCoach:LectureRecording"

        /** Matches the app's 50 MB limit (a little over 3 hours) plus margin. */
        private const val MAX_RECORDING_MS = 4L * 60 * 60 * 1000
    }
}
