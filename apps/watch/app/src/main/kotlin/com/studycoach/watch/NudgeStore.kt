package com.studycoach.watch

import android.content.Context
import androidx.core.content.edit
import com.studycoach.watch.nudge.HeartRateHistory
import com.studycoach.watch.nudge.NudgeConfig
import com.studycoach.watch.nudge.NudgeHistory
import java.time.Instant

/** Small on-watch store for the nudge: on/off, learned heart rate, past nudges. */
class NudgeStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE)

    var isEnabled: Boolean
        get() = prefs.getBoolean(KEY_ENABLED, false)
        set(value) = prefs.edit { putBoolean(KEY_ENABLED, value) }

    fun loadHeartRate(config: NudgeConfig): HeartRateHistory =
        HeartRateHistory.decode(prefs.getString(KEY_HEART_RATE, "").orEmpty(), config)

    fun saveHeartRate(history: HeartRateHistory) = prefs.edit { putString(KEY_HEART_RATE, history.encode()) }

    fun loadHistory(): NudgeHistory = NudgeHistory.decode(prefs.getString(KEY_HISTORY, "").orEmpty())

    fun saveHistory(history: NudgeHistory) = prefs.edit { putString(KEY_HISTORY, history.encode()) }

    /** No nudges until [until]: the student is in a session the watch started. */
    fun markSessionActive(until: Instant) = prefs.edit { putLong(KEY_SESSION_UNTIL, until.toEpochMilli()) }

    fun isSessionActive(now: Instant): Boolean = now.toEpochMilli() < prefs.getLong(KEY_SESSION_UNTIL, 0L)

    private companion object {
        const val FILE_NAME = "study_nudge"
        const val KEY_ENABLED = "enabled"
        const val KEY_HEART_RATE = "heart_rate_history"
        const val KEY_HISTORY = "nudge_history"
        const val KEY_SESSION_UNTIL = "session_until"
    }
}
