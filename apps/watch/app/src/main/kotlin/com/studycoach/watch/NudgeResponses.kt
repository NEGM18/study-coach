package com.studycoach.watch

import android.content.Context
import com.studycoach.watch.nudge.NudgeConfig
import java.time.Duration
import java.time.Instant

/** What happens when the student answers the nudge, from the notification or the screen. */
object NudgeResponses {
    /** No new nudge for a while after a yes: the session plus a little margin. */
    private val SESSION_QUIET_TIME: Duration = Duration.ofMinutes(PhoneLauncher.QUICK_SESSION_MINUTES + 10L)

    /** "Yes": start the session on the phone. True when the phone was reached. */
    suspend fun accept(context: Context): Boolean {
        val store = NudgeStore(context)
        val now = Instant.now()
        store.saveHistory(store.loadHistory().onAccepted())
        store.markSessionActive(now.plus(SESSION_QUIET_TIME))
        NudgeNotifier.cancelNudge(context)
        return PhoneLauncher.openQuickSession(context)
    }

    /** "Not now": wait longer before the next nudge. */
    fun decline(context: Context, config: NudgeConfig = NudgeConfig()) {
        val store = NudgeStore(context)
        store.saveHistory(store.loadHistory().onDeclined(Instant.now(), config))
        NudgeNotifier.cancelNudge(context)
    }
}
