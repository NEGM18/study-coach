package com.studycoach.watch.nudge

import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class NudgePolicyTest {
    private val config = NudgeConfig()
    private val policy = NudgePolicy(config)
    private val zone = ZoneId.of("Africa/Cairo")

    // 14:00 in Cairo (UTC+2): outside quiet hours.
    private val afternoon = Instant.parse("2026-12-23T12:00:00Z")
    private val calm = listOf(61, 62, 60, 63, 62, 61)
    private val quiet = listOf(-62.0, -60.0, -64.0, -58.0)

    private fun inputs(
        now: Instant = afternoon,
        history: NudgeHistory = NudgeHistory(),
        isSessionActive: Boolean = false,
        recentBpm: List<Int> = calm,
        restingBpm: Int = 60,
        sound: List<Double>? = quiet,
    ) = NudgeInputs(now, zone, history, isSessionActive, recentBpm, restingBpm, sound)

    private fun skipped(reason: SkipReason) = NudgeDecision.Skip(reason)

    @Test
    fun calmHeartAndQuietRoomNudges() {
        assertEquals(NudgeDecision.Nudge, policy.decide(inputs()))
    }

    @Test
    fun usesTheStudentsOwnRestingRateNotAFixedSixty() {
        val relaxedAtSeventy = listOf(70, 72, 71, 73, 70)
        assertEquals(skipped(SkipReason.HEART_RATE_NOT_CALM), policy.decide(inputs(recentBpm = relaxedAtSeventy)))
        assertEquals(NudgeDecision.Nudge, policy.decide(inputs(recentBpm = relaxedAtSeventy, restingBpm = 68)))
    }

    @Test
    fun raisedOrJumpyHeartRateSkips() {
        assertEquals(skipped(SkipReason.HEART_RATE_NOT_CALM), policy.decide(inputs(recentBpm = listOf(90, 92, 95, 91, 93))))
        assertEquals(skipped(SkipReason.HEART_RATE_UNSTEADY), policy.decide(inputs(recentBpm = listOf(55, 60, 62, 61, 75))))
        assertEquals(skipped(SkipReason.TOO_FEW_READINGS), policy.decide(inputs(recentBpm = listOf(60, 61, 0, 0))))
    }

    @Test
    fun noisyOrUnknownSoundSkips() {
        assertEquals(skipped(SkipReason.TOO_NOISY), policy.decide(inputs(sound = listOf(-30.0, -28.0, -35.0))))
        assertEquals(skipped(SkipReason.NO_SOUND_READING), policy.decide(inputs(sound = null)))
    }

    @Test
    fun respectsQuietHoursAcrossMidnight() {
        assertTrue(policy.isInQuietHours(LocalTime.of(23, 30)))
        assertTrue(policy.isInQuietHours(LocalTime.of(3, 0)))
        assertFalse(policy.isInQuietHours(LocalTime.of(8, 0)))
        assertFalse(policy.isInQuietHours(LocalTime.of(22, 59)))
        // 23:30 in Cairo.
        val lateNight = Instant.parse("2026-12-23T21:30:00Z")
        assertEquals(skipped(SkipReason.QUIET_HOURS), policy.decide(inputs(now = lateNight)))
    }

    @Test
    fun doesNotNudgeDuringASession() {
        assertEquals(skipped(SkipReason.SESSION_ACTIVE), policy.decide(inputs(isSessionActive = true)))
    }

    @Test
    fun waitsForTheCooldownAndTheSnooze() {
        val justShown = NudgeHistory().onShown(afternoon.minusSeconds(10 * 60), zone)
        assertEquals(skipped(SkipReason.COOLDOWN), policy.decide(inputs(history = justShown)))
        val shownEarlier = NudgeHistory().onShown(afternoon.minusSeconds(46 * 60), zone)
        assertEquals(NudgeDecision.Nudge, policy.decide(inputs(history = shownEarlier)))
        val snoozed = NudgeHistory().onDeclined(afternoon.minusSeconds(60), config)
        assertEquals(skipped(SkipReason.SNOOZED), policy.decide(inputs(history = snoozed)))
    }

    @Test
    fun stopsAtTheDailyLimit() {
        var history = NudgeHistory()
        repeat(config.maxNudgesPerDay) { history = history.onShown(afternoon.minusSeconds(5L * 3600), zone) }
        assertEquals(skipped(SkipReason.DAILY_LIMIT), policy.decide(inputs(history = history)))
    }

    @Test
    fun gatesCanStopBeforeSensorsAreUsed() {
        assertNull(policy.timeGate(NudgeHistory(), afternoon, zone, isSessionActive = false))
        assertNull(policy.heartRateGate(calm, 60))
        assertNull(policy.soundGate(quiet))
    }
}
