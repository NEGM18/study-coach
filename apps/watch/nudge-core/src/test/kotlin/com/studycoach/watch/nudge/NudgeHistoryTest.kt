package com.studycoach.watch.nudge

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class NudgeHistoryTest {
    private val config = NudgeConfig()
    private val zone = ZoneId.of("Africa/Cairo")
    private val now = Instant.parse("2026-12-23T12:00:00Z")

    @Test
    fun countsNudgesPerLocalDay() {
        val once = NudgeHistory().onShown(now, zone)
        val twice = once.onShown(now.plusSeconds(3600), zone)
        assertEquals(2, twice.shownOn(now.atZone(zone).toLocalDate()))
        assertEquals(0, twice.shownOn(now.atZone(zone).toLocalDate().plusDays(1)))
    }

    @Test
    fun notNowWaitsLongerEachTimeUpToTheMaximum() {
        assertEquals(Duration.ofMinutes(90), NudgeHistory.snoozeFor(0, config))
        assertEquals(Duration.ofMinutes(180), NudgeHistory.snoozeFor(1, config))
        assertEquals(Duration.ofHours(6), NudgeHistory.snoozeFor(2, config))
        assertEquals(Duration.ofHours(6), NudgeHistory.snoozeFor(50, config))
    }

    @Test
    fun yesClearsTheSnooze() {
        val declined = NudgeHistory().onDeclined(now, config).onDeclined(now, config)
        assertEquals(2, declined.declinesInARow)
        val accepted = declined.onAccepted()
        assertNull(accepted.snoozedUntil)
        assertEquals(0, accepted.declinesInARow)
    }

    @Test
    fun survivesEncodeAndDecode() {
        val history = NudgeHistory().onShown(now, zone).onDeclined(now, config)
        assertEquals(history, NudgeHistory.decode(history.encode()))
        assertEquals(NudgeHistory(), NudgeHistory.decode("garbage"))
        assertEquals(NudgeHistory(), NudgeHistory.decode(NudgeHistory().encode()))
    }
}
