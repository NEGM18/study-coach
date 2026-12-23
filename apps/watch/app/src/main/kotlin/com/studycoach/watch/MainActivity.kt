package com.studycoach.watch

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import com.studycoach.watch.nudge.NudgeConfig
import kotlinx.coroutines.launch

/** The watch app's one screen: turn study nudges on or off, and try one. */
class MainActivity : ComponentActivity() {
    private val config = NudgeConfig()
    private val store by lazy { NudgeStore(this) }
    private var screen by mutableStateOf(MainScreenState())

    private val permissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
            if (results.values.all { it }) {
                store.isEnabled = true
                startChecks()
                refresh()
            } else {
                screen = screen.copy(messageRes = R.string.permissions_needed)
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NudgeNotifier.createChannels(this)
        lifecycleScope.launch {
            val hasSensor = HeartRateSampler(this@MainActivity).isSupported()
            screen = screen.copy(hasHeartRateSensor = hasSensor)
        }
        setContent {
            MainScreen(
                state = screen,
                onTurnOn = ::turnOn,
                onTurnOff = ::turnOff,
                onTryNudge = ::tryNudge,
            )
        }
    }

    override fun onResume() {
        super.onResume()
        // Android can't restart the checks by itself after a reboot; opening the app does.
        if (store.isEnabled) {
            startChecks()
        }
        refresh()
    }

    private fun refresh() {
        val heartRate = store.loadHeartRate(config)
        screen = screen.copy(
            isEnabled = store.isEnabled,
            restingBpm = heartRate.restingBpm(),
            isRestingLearned = heartRate.isLearned(),
        )
    }

    private fun turnOn() {
        permissionLauncher.launch(requiredPermissions())
    }

    private fun turnOff() {
        store.isEnabled = false
        stopService(Intent(this, NudgeMonitorService::class.java))
        refresh()
    }

    private fun tryNudge() {
        NudgeNotifier.showNudge(this)
        startActivity(Intent(this, NudgeActivity::class.java))
    }

    private fun startChecks() {
        ContextCompat.startForegroundService(this, Intent(this, NudgeMonitorService::class.java))
    }

    private fun requiredPermissions(): Array<String> {
        val heartRate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            HEALTH_READ_HEART_RATE
        } else {
            Manifest.permission.BODY_SENSORS
        }
        val permissions = mutableListOf(heartRate, Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            permissions += Manifest.permission.POST_NOTIFICATIONS
        }
        return permissions.toTypedArray()
    }

    private companion object {
        const val HEALTH_READ_HEART_RATE = "android.permission.health.READ_HEART_RATE"
    }
}
