package com.studycoach.watch.nudge

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AmbientLevelTest {
    private fun tone(amplitude: Double, size: Int = 3200): ShortArray =
        ShortArray(size) { (amplitude * 32767 * sin(2 * PI * 440 * it / 16000.0)).toInt().toShort() }

    @Test
    fun silenceIsTheFloor() {
        assertEquals(AmbientLevel.SILENCE_DBFS, AmbientLevel.dbfs(ShortArray(1600)))
        assertEquals(AmbientLevel.SILENCE_DBFS, AmbientLevel.dbfs(ShortArray(0)))
    }

    @Test
    fun fullScaleSineIsAboutMinusThreeDb() {
        assertTrue(abs(AmbientLevel.dbfs(tone(1.0)) + 3.0) < 0.2)
    }

    @Test
    fun aTenthOfTheAmplitudeIsTwentyDbQuieter() {
        val loud = AmbientLevel.dbfs(tone(0.5))
        val quiet = AmbientLevel.dbfs(tone(0.05))
        assertTrue(abs(loud - quiet - 20.0) < 0.3)
    }

    @Test
    fun usesOnlyTheReadPart() {
        val samples = tone(0.5, 1600) + ShortArray(1600)
        assertTrue(AmbientLevel.dbfs(samples, 1600) > AmbientLevel.dbfs(samples))
    }

    @Test
    fun oneLoudChunkDoesNotMakeARoomNoisy() {
        val levels = listOf(-60.0, -58.0, -10.0, -61.0, -59.0)
        assertTrue(AmbientLevel.isQuiet(levels, -50.0))
        assertFalse(AmbientLevel.isQuiet(listOf(-30.0, -32.0, -60.0), -50.0))
        assertFalse(AmbientLevel.isQuiet(emptyList(), -50.0))
    }
}
