package com.studycoach.watch.nudge

import java.time.LocalDate
import kotlin.math.ceil
import kotlin.math.roundToInt

/**
 * Learns one student's resting heart rate from the readings the watch takes.
 *
 * Readings are kept as a count per beats-per-minute value for each of the last
 * [NudgeConfig.historyDays] days, so the store stays small however long the watch
 * runs. The resting rate is a low percentile of all kept readings: the rate the
 * student's heart sits at when they are calm.
 */
class HeartRateHistory(
    private val config: NudgeConfig = NudgeConfig(),
    days: List<Day> = emptyList(),
) {
    /** Readings of one day: `counts[i]` is how often `MIN_BPM + i` was read. */
    class Day(val epochDay: Long, val counts: IntArray = IntArray(BIN_COUNT))

    private val days: ArrayDeque<Day> = ArrayDeque(days.sortedBy { it.epochDay })

    /** Adds one reading. Readings outside a plausible human range are ignored. */
    fun add(bpm: Int, date: LocalDate) {
        if (bpm !in MIN_BPM..MAX_BPM) {
            return
        }
        dayFor(date.toEpochDay()).counts[bpm - MIN_BPM]++
        prune(date.toEpochDay())
    }

    /** Number of readings kept. */
    fun sampleCount(): Int = days.sumOf { it.counts.sum() }

    /** True once the learned rate is used instead of the default. */
    fun isLearned(): Boolean = sampleCount() >= config.minSamplesToLearn

    /** The student's resting rate, or the default until enough readings exist. */
    fun restingBpm(): Int {
        val total = sampleCount()
        if (total < config.minSamplesToLearn) {
            return config.defaultRestingBpm
        }
        val target = ceil(total * config.restingPercentile).toInt().coerceAtLeast(1)
        var seen = 0
        for (bin in 0 until BIN_COUNT) {
            seen += days.sumOf { it.counts[bin] }
            if (seen >= target) {
                return MIN_BPM + bin
            }
        }
        return config.defaultRestingBpm
    }

    /** Text form for storage: `day:bpm=count,bpm=count;day:...`. */
    fun encode(): String =
        days.joinToString(";") { day ->
            val bins = day.counts.withIndex()
                .filter { it.value > 0 }
                .joinToString(",") { "${MIN_BPM + it.index}=${it.value}" }
            "${day.epochDay}:$bins"
        }

    private fun dayFor(epochDay: Long): Day =
        days.firstOrNull { it.epochDay == epochDay }
            ?: Day(epochDay).also {
                days.addLast(it)
                days.sortBy { day -> day.epochDay }
            }

    private fun prune(today: Long) {
        days.removeAll { it.epochDay <= today - config.historyDays }
    }

    companion object {
        const val MIN_BPM = 35
        const val MAX_BPM = 200
        private const val BIN_COUNT = MAX_BPM - MIN_BPM + 1

        /** Reads [encode]'s text. Unreadable parts are skipped, never fatal. */
        fun decode(text: String, config: NudgeConfig = NudgeConfig()): HeartRateHistory {
            val days = text.split(';').mapNotNull { decodeDay(it) }
            return HeartRateHistory(config, days)
        }

        private fun decodeDay(text: String): Day? {
            val epochDay = text.substringBefore(':', "").toLongOrNull() ?: return null
            val day = Day(epochDay)
            text.substringAfter(':').split(',').forEach { pair ->
                val bpm = pair.substringBefore('=').toIntOrNull()
                val count = pair.substringAfter('=', "").toIntOrNull()
                if (bpm != null && count != null && bpm in MIN_BPM..MAX_BPM && count > 0) {
                    day.counts[bpm - MIN_BPM] = count
                }
            }
            return day
        }

        /** Rounds a sensor value to whole beats per minute. */
        fun toBpm(value: Double): Int = value.roundToInt()
    }
}
