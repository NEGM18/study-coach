package com.studycoach.study_coach

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LectureRecordingService.METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            val service = Intent(this, LectureRecordingService::class.java)
            when (call.method) {
                "start" -> {
                    service.putExtra(LectureRecordingService.EXTRA_CHANNEL, call.argument<String>("channel"))
                    service.putExtra(LectureRecordingService.EXTRA_TITLE, call.argument<String>("title"))
                    service.putExtra(LectureRecordingService.EXTRA_BODY, call.argument<String>("body"))
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(service)
                        } else {
                            startService(service)
                        }
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("start_failed", error.message, null)
                    }
                }
                "stop" -> {
                    stopService(service)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
