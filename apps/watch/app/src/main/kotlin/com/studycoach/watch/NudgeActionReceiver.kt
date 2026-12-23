package com.studycoach.watch

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Handles "Not now" on the notification. "Yes" opens [NudgeActivity] instead. */
class NudgeActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_DECLINE) {
            NudgeResponses.decline(context)
        }
    }

    companion object {
        const val ACTION_DECLINE = "com.studycoach.watch.action.DECLINE_NUDGE"
    }
}
