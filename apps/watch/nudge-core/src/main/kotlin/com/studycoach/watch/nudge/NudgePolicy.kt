package com.studycoach.watch.nudge

import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId

/** Why the watch did not nudge this time. */
enum class SkipReason {
    QUIET_HOURS,
    SESSION_ACTIVE,
    SNOOZED,
    COOLDOWN,
    DAILY_LIMIT,
    TOO_FEW_READINGS,
    HEART_RATE_NOT_CALM,
    HEART_RATE_UNSTEADY,
    NO_SOUND_READING,
    TOO_NOISY,
}

/** The outcome of one check. */
sealed interface NudgeDecision {
    /** Buzz and ask "Do you have 2 minutes?". */
    data object Nudge : NudgeDecision

    /** Stay quiet, for [reason]. */
    data class Skip(val reason: SkipReason) : NudgeDecision
}

/** Everything one check looks at. */
data class NudgeInputs(
    val now: Instant,
    val zone: ZoneId,
    val history: NudgeHistory,
    val isSessionActive: Boolean,
    val recentBpm: List<Int>,
    val restingBpm: Int,
    /** Loudness of short sound chunks; null when the microphone could not be read. */
    val soundLevelsDbfs: List<Double>?,
)

/**
 * Decides when to nudge: calm heart rate (near the student's own resting rate) and a
 * quiet place, outside quiet hours, not during a session, and not too often.
 *
 * The checks are split so the watch can stop early: [timeGate] needs no sensors,
 * [heartRateGate] needs only heart rate, and the microphone is opened only when both
 * pass.
 */
class NudgePolicy(private val config: NudgeConfig = NudgeConfig()) {

    /** Checks that need no sensors. Null means go on and measure. */
    fun timeGate(
        history: NudgeHistory,
        now: Instant,
        zone: ZoneId,
        isSessionActive: Boolean,
    ): SkipReason? {
        val local = now.atZone(zone)
        val lastShown = history.lastShownAt
        val snoozedUntil = history.snoozedUntil
        return when {
            isInQuietHours(local.toLocalTime()) -> SkipReason.QUIET_HOURS
            isSessionActive -> SkipReason.SESSION_ACTIVE
            snoozedUntil != null && now.isBefore(snoozedUntil) -> SkipReason.SNOOZED
            lastShown != null && now.isBefore(lastShown.plus(config.cooldown)) -> SkipReason.COOLDOWN
            history.shownOn(local.toLocalDate()) >= config.maxNudgesPerDay -> SkipReason.DAILY_LIMIT
            else -> null
        }
    }

    /** Heart-rate check. Null means calm: go on and listen. */
    fun heartRateGate(recentBpm: List<Int>, restingBpm: Int): SkipReason? {
        val readings = recentBpm.filter { it in HeartRateHistory.MIN_BPM..HeartRateHistory.MAX_BPM }
        if (readings.size < config.minCalmSamples) {
            return SkipReason.TOO_FEW_READINGS
        }
        val median = AmbientLevel.median(readings.map { it.toDouble() })
        return when {
            median > restingBpm + config.calmMarginBpm -> SkipReason.HEART_RATE_NOT_CALM
            readings.max() - readings.min() > config.maxCalmSpreadBpm -> SkipReason.HEART_RATE_UNSTEADY
            else -> null
        }
    }

    /** Sound check. Null means quiet. */
    fun soundGate(soundLevelsDbfs: List<Double>?): SkipReason? =
        when {
            soundLevelsDbfs.isNullOrEmpty() -> SkipReason.NO_SOUND_READING
            !AmbientLevel.isQuiet(soundLevelsDbfs, config.quietThresholdDbfs) -> SkipReason.TOO_NOISY
            else -> null
        }

    /** The full decision for one check. */
    fun decide(inputs: NudgeInputs): NudgeDecision {
        val reason = timeGate(inputs.history, inputs.now, inputs.zone, inputs.isSessionActive)
            ?: heartRateGate(inputs.recentBpm, inputs.restingBpm)
            ?: soundGate(inputs.soundLevelsDbfs)
        return if (reason == null) NudgeDecision.Nudge else NudgeDecision.Skip(reason)
    }

    /** True inside quiet hours; handles hours that cross midnight. */
    fun isInQuietHours(time: LocalTime): Boolean {
        val start = config.quietHoursStart
        val end = config.quietHoursEnd
        return if (start <= end) {
            time >= start && time < end
        } else {
            time >= start || time < end
        }
    }
}
