package com.studycoach.watch.nudge

import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class HeartRateHistoryTest {
    private val config = NudgeConfig(minSamplesToLearn = 10)
    private val today = LocalDate.of(2026, 12, 23)

    @Test
    fun usesDefaultUntilEnoughReadings() {
        val history = HeartRateHistory(config)
        repeat(9) { history.add(72, today) }
        assertFalse(history.isLearned())
        assertEquals(60, history.restingBpm())
    }

    @Test
    fun learnsALowPercentileOfTheStudentsOwnReadings() {
        val history = HeartRateHistory(config)
        // A student whose heart rests near 70, not 60.
        listOf(70, 70, 71, 72, 75, 80, 85, 90, 95, 100).forEach { history.add(it, today) }
        assertTrue(history.isLearned())
        assertEquals(70, history.restingBpm())
    }

    @Test
    fun ignoresSensorGlitches() {
        val history = HeartRateHistory(config)
        history.add(0, today)
        history.add(250, today)
        assertEquals(0, history.sampleCount())
    }

    @Test
    fun dropsDaysOlderThanTheWindow() {
        val history = HeartRateHistory(config.copy(historyDays = 7))
        repeat(5) { history.add(50, today.minusDays(7)) }
        history.add(70, today)
        assertEquals(1, history.sampleCount())
    }

    @Test
    fun survivesEncodeAndDecode() {
        val history = HeartRateHistory(config)
        repeat(6) { history.add(64, today) }
        repeat(6) { history.add(66, today.minusDays(1)) }
        val restored = HeartRateHistory.decode(history.encode(), config)
        assertEquals(12, restored.sampleCount())
        assertEquals(history.restingBpm(), restored.restingBpm())
    }

    @Test
    fun decodeSkipsGarbage() {
        val restored = HeartRateHistory.decode("not:valid;20000:64=3,abc=1,999=2", config)
        assertEquals(3, restored.sampleCount())
        assertEquals(0, HeartRateHistory.decode("", config).sampleCount())
    }
}
