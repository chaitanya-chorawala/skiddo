package dev.skiddo.poc.skiddo_playback_poc

import android.app.ActivityManager
import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.os.Debug
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Disposable Phase 0.5a activity extending AudioServiceActivity.
 * Exposes read-only diagnostic snapshots (no MediaStore, no DSP, no PII).
 */
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.skiddo.poc/diagnostics",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceInfo" -> {
                    result.success(
                        mapOf(
                            "manufacturer" to Build.MANUFACTURER,
                            "model" to Build.MODEL,
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "release" to Build.VERSION.RELEASE,
                        ),
                    )
                }

                "getRuntimeSnapshot" -> {
                    val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val memInfo = Debug.MemoryInfo()
                    Debug.getMemoryInfo(memInfo)

                    var audioServiceRunning = false
                    var audioServiceForeground = false
                    @Suppress("DEPRECATION")
                    for (info in am.getRunningServices(50)) {
                        if (info.service.className == "com.ryanheise.audioservice.AudioService") {
                            audioServiceRunning = true
                            audioServiceForeground = info.foreground
                            break
                        }
                    }

                    result.success(
                        mapOf(
                            "totalPssKb" to memInfo.totalPss,
                            "nativePssKb" to memInfo.nativePss,
                            "dalvikPssKb" to memInfo.dalvikPss,
                            "isMusicActive" to audioManager.isMusicActive,
                            "audioServiceRunning" to audioServiceRunning,
                            "audioServiceForeground" to audioServiceForeground,
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }
    }
}
