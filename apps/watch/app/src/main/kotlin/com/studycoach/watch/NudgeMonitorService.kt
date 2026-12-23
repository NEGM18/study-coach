package com.studycoach.watch

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.util.Log
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import androidx.lifecycle.lifecycleScope
import com.studycoach.watch.nudge.NudgeConfig
import com.studycoach.watch.nudge.NudgeDecision
import com.studycoach.watch.nudge.NudgeInputs
import com.studycoach.watch.nudge.NudgePolicy
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * Runs the nudge checks while study nudges are on.
 *
 * Every few minutes: skip early for quiet hours, cooldown, snooze or a running
 * session; otherwise read heart rate for a short window, learn the resting rate
 * from it, and only if the heart is calm, listen for a few seconds to judge how
 * loud the room is. Calm and quiet means buzz and ask "Do you have 2 minutes?".
 */
class NudgeMonitorService : LifecycleService() {
    private val config = NudgeConfig()
    private val policy = NudgePolicy(config)
    private var checks: Job? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        val store = NudgeStore(this)
        if (intent?.action == ACTION_STOP || !store.isEnabled || !startInForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (checks?.isActive != true) {
            checks = lifecycleScope.launch { runChecks(store) }
        }
        // Not sticky: Android doesn't let a microphone service restart itself from the
        // background, so the watch app restarts it the next time it is opened.
        return START_NOT_STICKY
    }

    private fun startInForeground(): Boolean {
        NudgeNotifier.createChannels(this)
        return try {
            ServiceCompat.startForeground(
                this,
                NudgeNotifier.MONITOR_NOTIFICATION_ID,
                NudgeNotifier.monitorNotification(this),
                foregroundTypes(),
            )
            true
        } catch (e: RuntimeException) {
            Log.w(TAG, "Could not start the nudge checks", e)
            false
        }
    }

    private fun foregroundTypes(): Int {
        var types = 0
        if (isGranted(Manifest.permission.RECORD_AUDIO)) {
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH
        }
        return types
    }

    private suspend fun runChecks(store: NudgeStore) {
        val heartRate = HeartRateSampler(this)
        val sound = SoundLevelSampler(this)
        while (currentCoroutineContext().isActive && store.isEnabled) {
            try {
                checkOnce(store, heartRate, sound)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w(TAG, "Nudge check failed", e)
            }
            delay(CHECK_INTERVAL.toMillis())
        }
        stopSelf()
    }

    private suspend fun checkOnce(store: NudgeStore, heartRate: HeartRateSampler, sound: SoundLevelSampler) {
        val now = Instant.now()
        val zone = ZoneId.systemDefault()
        val history = store.loadHistory()
        val isSessionActive = store.isSessionActive(now)
        policy.timeGate(history, now, zone, isSessionActive)?.let { return skip(it.name) }

        val bpm = heartRate.sample(HEART_RATE_WINDOW)
        val resting = learnRestingRate(store, bpm, now.atZone(zone).toLocalDate())
        policy.heartRateGate(bpm, resting)?.let { return skip(it.name) }

        val levels = sound.sample(SOUND_WINDOW)
        val decision = policy.decide(NudgeInputs(now, zone, history, isSessionActive, bpm, resting, levels))
        if (decision is NudgeDecision.Skip) {
            return skip(decision.reason.name)
        }
        NudgeNotifier.showNudge(this)
        store.saveHistory(history.onShown(now, zone))
        Log.i(TAG, "Nudged: heart rate near resting $resting, room quiet")
    }

    private fun learnRestingRate(store: NudgeStore, bpm: List<Int>, today: LocalDate): Int {
        val history = store.loadHeartRate(config)
        bpm.forEach { history.add(it, today) }
        store.saveHeartRate(history)
        return history.restingBpm()
    }

    private fun skip(reason: String) {
        Log.d(TAG, "No nudge: $reason")
    }

    private fun isGranted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    companion object {
        const val ACTION_STOP = "com.studycoach.watch.action.STOP_NUDGES"
        private const val TAG = "StudyNudge"
        private val CHECK_INTERVAL: Duration = Duration.ofMinutes(5)
        private val HEART_RATE_WINDOW: Duration = Duration.ofSeconds(40)
        private val SOUND_WINDOW: Duration = Duration.ofSeconds(4)
    }
}
