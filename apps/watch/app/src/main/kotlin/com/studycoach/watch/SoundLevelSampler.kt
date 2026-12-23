package com.studycoach.watch

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.SystemClock
import androidx.core.content.ContextCompat
import com.studycoach.watch.nudge.AmbientLevel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.time.Duration
import kotlin.coroutines.coroutineContext

/**
 * Measures how loud the room is for a few seconds. Each 200 ms chunk becomes one
 * loudness number; the audio is dropped straight away and never saved or sent.
 */
class SoundLevelSampler(private val context: Context) {

    /** Loudness of each chunk, or null when the microphone can't be used. */
    suspend fun sample(window: Duration): List<Double>? = withContext(Dispatchers.IO) {
        if (!hasPermission()) {
            return@withContext null
        }
        val record = open() ?: return@withContext null
        val chunk = ShortArray(SAMPLE_RATE / CHUNKS_PER_SECOND)
        val levels = mutableListOf<Double>()
        try {
            record.startRecording()
            val end = SystemClock.elapsedRealtime() + window.toMillis()
            while (SystemClock.elapsedRealtime() < end) {
                coroutineContext.ensureActive()
                val read = record.read(chunk, 0, chunk.size)
                if (read > 0) {
                    levels += AmbientLevel.dbfs(chunk, read)
                }
            }
        } catch (e: IllegalStateException) {
            return@withContext null
        } finally {
            runCatching { record.stop() }
            record.release()
        }
        levels.takeIf { it.isNotEmpty() }
    }

    private fun hasPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    @Suppress("MissingPermission") // Checked in hasPermission().
    private fun open(): AudioRecord? {
        val minBuffer = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL, ENCODING)
        if (minBuffer <= 0) {
            return null
        }
        val record = runCatching {
            AudioRecord(MediaRecorder.AudioSource.MIC, SAMPLE_RATE, CHANNEL, ENCODING, maxOf(minBuffer, SAMPLE_RATE))
        }.getOrNull() ?: return null
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            return null
        }
        return record
    }

    private companion object {
        const val SAMPLE_RATE = 16_000
        const val CHUNKS_PER_SECOND = 5
        const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
    }
}
