package com.studycoach.watch

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.concurrent.futures.await
import androidx.wear.remote.interactions.RemoteActivityHelper
import java.util.concurrent.Executors

/**
 * Opens the 2-minute session in the Study Coach phone app.
 *
 * RemoteActivityHelper sends the intent to the paired phone over the Wearable Data
 * Layer; the phone app's deep link (`studycoach://app/session/quick`) opens the
 * session screen.
 */
object PhoneLauncher {
    const val QUICK_SESSION_MINUTES = 2
    private const val TAG = "StudyNudge"
    private val QUICK_SESSION_URI: Uri =
        Uri.parse("studycoach://app/session/quick?minutes=$QUICK_SESSION_MINUTES&source=watch")

    /** True when the phone accepted the request. */
    suspend fun openQuickSession(context: Context): Boolean {
        val intent = Intent(Intent.ACTION_VIEW, QUICK_SESSION_URI).addCategory(Intent.CATEGORY_BROWSABLE)
        val executor = Executors.newSingleThreadExecutor()
        return try {
            RemoteActivityHelper(context.applicationContext, executor).startRemoteActivity(intent).await()
            true
        } catch (e: Exception) {
            Log.w(TAG, "Could not open the session on the phone", e)
            false
        } finally {
            executor.shutdown()
        }
    }
}
