package com.studycoach.watch.nudge

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** What happened with past nudges: drives the cooldown, the daily limit and "Not now". */
data class NudgeHistory(
    val lastShownAt: Instant? = null,
    val snoozedUntil: Instant? = null,
    val declinesInARow: Int = 0,
    val shownOn: LocalDate? = null,
    val shownThatDay: Int = 0,
) {
    /** Nudges already shown on [today]. */
    fun shownOn(today: LocalDate): Int = if (shownOn == today) shownThatDay else 0

    /** Record that a nudge was just shown. */
    fun onShown(now: Instant, zone: ZoneId): NudgeHistory {
        val today = now.atZone(zone).toLocalDate()
        return copy(lastShownAt = now, shownOn = today, shownThatDay = shownOn(today) + 1)
    }

    /** The student said yes: clear any snooze. */
    fun onAccepted(): NudgeHistory = copy(snoozedUntil = null, declinesInARow = 0)

    /** The student said "Not now": wait longer each time, up to the maximum. */
    fun onDeclined(now: Instant, config: NudgeConfig): NudgeHistory {
        val wait = snoozeFor(declinesInARow, config)
        return copy(snoozedUntil = now.plus(wait), declinesInARow = declinesInARow + 1)
    }

    /** Text form for storage. */
    fun encode(): String =
        listOf(
            lastShownAt?.toEpochMilli()?.toString().orEmpty(),
            snoozedUntil?.toEpochMilli()?.toString().orEmpty(),
            declinesInARow.toString(),
            shownOn?.toEpochDay()?.toString().orEmpty(),
            shownThatDay.toString(),
        ).joinToString("|")

    companion object {
        /** Reads [encode]'s text; anything unreadable starts fresh. */
        fun decode(text: String): NudgeHistory {
            val parts = text.split('|')
            if (parts.size != 5) {
                return NudgeHistory()
            }
            return NudgeHistory(
                lastShownAt = parts[0].toLongOrNull()?.let(Instant::ofEpochMilli),
                snoozedUntil = parts[1].toLongOrNull()?.let(Instant::ofEpochMilli),
                declinesInARow = parts[2].toIntOrNull() ?: 0,
                shownOn = parts[3].toLongOrNull()?.let(LocalDate::ofEpochDay),
                shownThatDay = parts[4].toIntOrNull() ?: 0,
            )
        }

        /** Wait after a "Not now", given how many came right before it. */
        fun snoozeFor(previousDeclines: Int, config: NudgeConfig): Duration {
            var wait = config.firstSnooze
            repeat(previousDeclines.coerceAtMost(MAX_DOUBLINGS)) { wait = wait.multipliedBy(2) }
            return if (wait > config.maxSnooze) config.maxSnooze else wait
        }

        private const val MAX_DOUBLINGS = 8
    }
}
