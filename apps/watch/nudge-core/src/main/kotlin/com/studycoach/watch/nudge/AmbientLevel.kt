package com.studycoach.watch.nudge

import kotlin.math.log10
import kotlin.math.sqrt

/**
 * Turns microphone samples into a loudness level, so the watch can tell a quiet
 * room from a noisy one. Only the level is kept; the audio itself never leaves
 * memory and is never saved or sent.
 */
object AmbientLevel {
    /** Level reported for digital silence. */
    const val SILENCE_DBFS = -96.0
    private const val FULL_SCALE = 32768.0

    /** Loudness of 16-bit PCM samples in dBFS (0 is the loudest possible). */
    fun dbfs(samples: ShortArray, count: Int = samples.size): Double {
        val n = count.coerceIn(0, samples.size)
        if (n == 0) {
            return SILENCE_DBFS
        }
        var sumOfSquares = 0.0
        for (i in 0 until n) {
            val s = samples[i].toDouble()
            sumOfSquares += s * s
        }
        val rms = sqrt(sumOfSquares / n)
        if (rms <= 0.0) {
            return SILENCE_DBFS
        }
        return (20 * log10(rms / FULL_SCALE)).coerceAtLeast(SILENCE_DBFS)
    }

    /**
     * True when the place is quiet. Uses the median of short chunks, so one cough
     * or closing door doesn't count as a noisy room.
     */
    fun isQuiet(chunkLevelsDbfs: List<Double>, thresholdDbfs: Double): Boolean {
        if (chunkLevelsDbfs.isEmpty()) {
            return false
        }
        return median(chunkLevelsDbfs) <= thresholdDbfs
    }

    /** Median of a non-empty list. */
    fun median(values: List<Double>): Double {
        val sorted = values.sorted()
        val mid = sorted.size / 2
        return if (sorted.size % 2 == 1) sorted[mid] else (sorted[mid - 1] + sorted[mid]) / 2
    }
}
