package com.studycoach.watch.nudge

import java.time.Duration
import java.time.LocalTime

/**
 * Every threshold the study nudge uses, in one place.
 *
 * The presentation says "heart rate about 60". People differ a lot, so 60 is only
 * the starting guess: once the watch has enough readings it uses the student's own
 * resting rate ([HeartRateHistory.restingBpm]) and calls a reading calm when it is
 * within [calmMarginBpm] of that.
 */
data class NudgeConfig(
    /** Resting rate assumed before the watch has learned the student's own. */
    val defaultRestingBpm: Int = 60,
    /** Readings needed before the learned resting rate replaces the default. */
    val minSamplesToLearn: Int = 120,
    /** The resting rate is this low percentile of the student's readings. */
    val restingPercentile: Double = 0.10,
    /** Days of readings kept for learning the resting rate. */
    val historyDays: Int = 7,
    /** A reading counts as calm when it is at most this far above resting. */
    val calmMarginBpm: Int = 8,
    /** Readings needed in one check before the heart rate can count as calm. */
    val minCalmSamples: Int = 5,
    /** Highest minus lowest reading in one check; above this the rate is still settling. */
    val maxCalmSpreadBpm: Int = 12,
    /** The place counts as quiet when the median loudness is at or below this. */
    val quietThresholdDbfs: Double = -50.0,
    /** Shortest gap between two nudges. */
    val cooldown: Duration = Duration.ofMinutes(45),
    /** Wait after the first "Not now"; it doubles with each "Not now" in a row. */
    val firstSnooze: Duration = Duration.ofMinutes(90),
    /** Longest wait after "Not now". */
    val maxSnooze: Duration = Duration.ofHours(6),
    /** Most nudges shown in one day. */
    val maxNudgesPerDay: Int = 4,
    /** No nudges from this time... */
    val quietHoursStart: LocalTime = LocalTime.of(23, 0),
    /** ...until this time. */
    val quietHoursEnd: LocalTime = LocalTime.of(8, 0),
)
