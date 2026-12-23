package com.studycoach.watch

import android.content.Context
import androidx.concurrent.futures.await
import androidx.health.services.client.HealthServices
import androidx.health.services.client.MeasureCallback
import androidx.health.services.client.data.Availability
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.DeltaDataType
import com.studycoach.watch.nudge.HeartRateHistory
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Duration

/** Reads heart rate through Health Services for a short window, then lets the sensor sleep. */
class HeartRateSampler(context: Context) {
    private val client = HealthServices.getClient(context.applicationContext).measureClient

    /** True when the watch can measure heart rate. */
    suspend fun isSupported(): Boolean =
        runCatching {
            DataType.HEART_RATE_BPM in client.getCapabilitiesAsync().await().supportedDataTypesMeasure
        }.getOrDefault(false)

    /** Heart-rate readings taken during [window]. Empty when the sensor gives none. */
    suspend fun sample(window: Duration): List<Int> {
        val readings = mutableListOf<Int>()
        withTimeoutOrNull(window.toMillis()) {
            readings().collect { readings += it }
        }
        return readings
    }

    private fun readings(): Flow<Int> = callbackFlow {
        val callback = object : MeasureCallback {
            override fun onAvailabilityChanged(dataType: DeltaDataType<*, *>, availability: Availability) = Unit

            override fun onDataReceived(data: DataPointContainer) {
                data.getData(DataType.HEART_RATE_BPM).forEach { point ->
                    trySend(HeartRateHistory.toBpm(point.value))
                }
            }
        }
        client.registerMeasureCallback(DataType.HEART_RATE_BPM, callback)
        awaitClose { client.unregisterMeasureCallbackAsync(DataType.HEART_RATE_BPM, callback) }
    }
}
