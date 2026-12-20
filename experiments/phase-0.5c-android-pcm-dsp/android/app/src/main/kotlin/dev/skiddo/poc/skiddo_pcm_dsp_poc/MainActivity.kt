package dev.skiddo.poc.skiddo_pcm_dsp_poc

import android.content.Intent
import android.os.Build
import android.os.Debug
import android.os.Process
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Disposable Phase 0.5c Kotlin bridge for bounded-chunk MediaExtractor + MediaCodec
 * PCM decoding, native streaming LUFS/RMS/peak comparison, cancellation, and
 * device/memory telemetry.
 *
 * Uses only app-private externalFilesDir/cacheDir — zero storage or network permissions.
 */
class MainActivity : FlutterActivity() {
    private val decodeExecutor = Executors.newSingleThreadExecutor()
    private val activeCancelFlag = AtomicBoolean(false)
    private val tempSeq = AtomicLong(0L)
    private val decoder = AudioPcmDecoder()
    private var autoRunRequested = false

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        autoRunRequested = intent.getBooleanExtra("autoRun", false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        autoRunRequested = intent?.getBooleanExtra("autoRun", false) ?: false

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.skiddo.poc/pcm_dsp",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getEnvironment" -> {
                    val baseExt = getExternalFilesDir(null)
                    val fixturesDir = File(baseExt, "fixtures")
                    val resultsDir = File(baseExt, "results")
                    fixturesDir.mkdirs()
                    resultsDir.mkdirs()
                    val mem = Debug.MemoryInfo()
                    Debug.getMemoryInfo(mem)
                    val shouldAutoRun = autoRunRequested
                    autoRunRequested = false
                    result.success(
                        mapOf(
                            "manufacturer" to Build.MANUFACTURER,
                            "model" to Build.MODEL,
                            "device" to Build.DEVICE,
                            "fingerprint" to Build.FINGERPRINT,
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "release" to Build.VERSION.RELEASE,
                            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                            "fixturesDir" to fixturesDir.absolutePath,
                            "resultsDir" to resultsDir.absolutePath,
                            "cacheDir" to cacheDir.absolutePath,
                            "autoRun" to shouldAutoRun,
                            "totalPssKb" to mem.totalPss,
                            "nativePssKb" to mem.nativePss,
                            "dalvikPssKb" to mem.dalvikPss,
                            "cpuTimeMs" to Process.getElapsedCpuTime(),
                        ),
                    )
                }

                "getMemorySnapshot" -> {
                    val mem = Debug.MemoryInfo()
                    Debug.getMemoryInfo(mem)
                    result.success(
                        mapOf(
                            "totalPssKb" to mem.totalPss,
                            "nativePssKb" to mem.nativePss,
                            "dalvikPssKb" to mem.dalvikPss,
                            "cpuTimeMs" to Process.getElapsedCpuTime(),
                            "elapsedMs" to SystemClock.elapsedRealtime(),
                        ),
                    )
                }

                "cancelDecode" -> {
                    activeCancelFlag.set(true)
                    result.success(true)
                }

                "decodeFile" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "filePath is empty", null)
                        return@setMethodCallHandler
                    }
                    val mode = call.argument<String>("mode") ?: "native_stream"
                    val chunkFrames = call.argument<Int>("chunkFrames") ?: 16384
                    val targetSampleRateHz = call.argument<Int>("targetSampleRateHz") ?: 22050
                    val timeoutMs = call.argument<Number>("timeoutMs")?.toLong() ?: 60_000L
                    val computeNativeDsp = call.argument<Boolean>("computeNativeDsp") ?: true
                    val simulateCancelAfterMs = call.argument<Number>("simulateCancelAfterMs")?.toLong() ?: 0L
                    val preserveChannels = call.argument<Boolean>("preserveChannels") ?: true

                    val tempFile = if (mode == "temp_pcm_file") {
                        File(cacheDir, "skiddo_05c_${tempSeq.incrementAndGet()}.f32.pcm")
                    } else {
                        null
                    }
                    activeCancelFlag.set(false)

                    decodeExecutor.execute {
                        val res = decoder.decode(
                            filePath = filePath,
                            mode = mode,
                            chunkFrames = chunkFrames,
                            targetSampleRateHz = targetSampleRateHz,
                            tempOutputFile = tempFile,
                            cancelFlag = activeCancelFlag,
                            timeoutMs = timeoutMs,
                            computeNativeDsp = computeNativeDsp,
                            simulateCancelAfterMs = simulateCancelAfterMs,
                            preserveChannels = preserveChannels,
                        )
                        runOnUiThread { result.success(res) }
                    }
                }

                "benchmarkNativeLufsOnPcmFile" -> {
                    val pcmPath = call.argument<String>("pcmPath")
                    val sampleRateHz = call.argument<Int>("sampleRateHz") ?: 22050
                    val channels = (call.argument<Int>("channels") ?: 1).coerceAtLeast(1)
                    val chunkFrames = (call.argument<Int>("chunkFrames") ?: 16384).coerceIn(512, 131_072)
                    if (pcmPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "pcmPath is empty", null)
                        return@setMethodCallHandler
                    }
                    decodeExecutor.execute {
                        val res = runNativeLufsOnFloat32File(pcmPath, sampleRateHz, channels, chunkFrames)
                        runOnUiThread { result.success(res) }
                    }
                }

                "deleteTempFile" -> {
                    val path = call.argument<String>("path")
                    var deleted = false
                    if (!path.isNullOrBlank()) {
                        val f = File(path)
                        if (f.canonicalPath.startsWith(cacheDir.canonicalPath) && f.exists()) {
                            deleted = f.delete()
                        }
                    }
                    result.success(deleted)
                }

                "cleanupTempCache" -> {
                    var count = 0
                    cacheDir.listFiles()?.forEach { f ->
                        if (f.name.startsWith("skiddo_05c_") && f.delete()) {
                            count++
                        }
                    }
                    result.success(count)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun runNativeLufsOnFloat32File(
        pcmPath: String,
        sampleRateHz: Int,
        channels: Int,
        chunkFrames: Int,
    ): Map<String, Any?> {
        val t0 = SystemClock.elapsedRealtimeNanos()
        val cpu0 = Process.getElapsedCpuTime()
        return try {
            val safeCh = channels.coerceAtLeast(1)
            val file = File(pcmPath)
            val meter = NativeLufsMeter(sampleRateHz, safeCh)
            val frameBytes = safeCh * 4
            val byteBuf = ByteArray(chunkFrames * frameBytes)
            val bb = ByteBuffer.wrap(byteBuf).order(ByteOrder.LITTLE_ENDIAN)
            val floatBuf = FloatArray(chunkFrames * safeCh)

            BufferedInputStream(FileInputStream(file), 64 * 1024).use { input ->
                while (true) {
                    var filled = 0
                    while (filled < byteBuf.size) {
                        val n = input.read(byteBuf, filled, byteBuf.size - filled)
                        if (n <= 0) break
                        filled += n
                    }
                    val frames = filled / frameBytes
                    if (frames <= 0) break
                    val samples = frames * safeCh
                    bb.position(0)
                    bb.limit(samples * 4)
                    for (i in 0 until samples) {
                        floatBuf[i] = bb.float
                    }
                    meter.processInterleaved(floatBuf, frames)
                    if (filled < byteBuf.size) break
                }
            }
            val elapsedMs = (SystemClock.elapsedRealtimeNanos() - t0) / 1_000_000.0
            val cpuMs = (Process.getElapsedCpuTime() - cpu0).coerceAtLeast(0L)
            mapOf(
                "ok" to true,
                "elapsedMs" to elapsedMs,
                "cpuTimeMs" to cpuMs,
                "dsp" to meter.finalizeResult(),
            )
        } catch (t: Throwable) {
            val elapsedMs = (SystemClock.elapsedRealtimeNanos() - t0) / 1_000_000.0
            mapOf(
                "ok" to false,
                "elapsedMs" to elapsedMs,
                "error" to "${t.javaClass.simpleName}: ${t.message}",
            )
        }
    }

    override fun onDestroy() {
        activeCancelFlag.set(true)
        decodeExecutor.shutdownNow()
        super.onDestroy()
    }
}
