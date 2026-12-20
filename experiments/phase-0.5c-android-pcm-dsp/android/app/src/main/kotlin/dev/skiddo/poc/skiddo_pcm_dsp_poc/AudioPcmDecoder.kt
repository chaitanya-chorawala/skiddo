package dev.skiddo.poc.skiddo_pcm_dsp_poc

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Debug
import android.os.Process
import android.os.SystemClock
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Bounded-chunk Android MediaExtractor + MediaCodec PCM decoder.
 *
 * Supports two benchmark modes:
 *   - "native_stream": decodes bounded PCM chunks, feeds NativeLufsMeter inline
 *     (zero temp file I/O, zero sample IPC).
 *   - "temp_pcm_file": decodes bounded PCM chunks, also writes mono float32 PCM
 *     downsampled to [targetSampleRateHz] (default 22050 Hz) to a temporary
 *     file for Dart-isolate DSP analysis.
 *
 * Always releases MediaCodec and MediaExtractor in finally blocks and checks
 * [cancelFlag] and [timeoutMs] on every iteration.
 */
class AudioPcmDecoder {
    companion object {
        private const val DEQUEUE_TIMEOUT_US = 10_000L
        private const val PCM_24BIT_PACKED = 21 // AudioFormat.ENCODING_PCM_24BIT_PACKED (API 31+)
        private const val PCM_32BIT = 22        // AudioFormat.ENCODING_PCM_32BIT (API 31+)
        private const val PCM_8BIT = 3          // AudioFormat.ENCODING_PCM_8BIT

        fun encodingName(encoding: Int): String = when (encoding) {
            AudioFormat.ENCODING_PCM_16BIT -> "PCM_16BIT"
            AudioFormat.ENCODING_PCM_FLOAT -> "PCM_FLOAT"
            PCM_8BIT -> "PCM_8BIT"
            PCM_24BIT_PACKED -> "PCM_24BIT_PACKED"
            PCM_32BIT -> "PCM_32BIT"
            else -> "UNKNOWN($encoding)"
        }

        fun bitDepthForEncoding(encoding: Int): Int = when (encoding) {
            PCM_8BIT -> 8
            AudioFormat.ENCODING_PCM_16BIT -> 16
            PCM_24BIT_PACKED -> 24
            AudioFormat.ENCODING_PCM_32BIT, AudioFormat.ENCODING_PCM_FLOAT -> 32
            else -> 0
        }

        fun bytesPerSampleForEncoding(encoding: Int): Int = when (encoding) {
            PCM_8BIT -> 1
            AudioFormat.ENCODING_PCM_16BIT -> 2
            PCM_24BIT_PACKED -> 3
            PCM_32BIT, AudioFormat.ENCODING_PCM_FLOAT -> 4
            else -> 0
        }
    }

    fun decode(
        filePath: String,
        mode: String,
        chunkFrames: Int,
        targetSampleRateHz: Int,
        tempOutputFile: File?,
        cancelFlag: AtomicBoolean,
        timeoutMs: Long,
        computeNativeDsp: Boolean,
        simulateCancelAfterMs: Long = 0L,
        preserveChannels: Boolean = true,
    ): Map<String, Any?> {
        val wallStartNs = SystemClock.elapsedRealtimeNanos()
        val cpuStartMs = Process.getElapsedCpuTime()
        val safeChunkFrames = chunkFrames.coerceIn(512, 131_072)
        val writeTempFile = mode == "temp_pcm_file" && tempOutputFile != null

        var extractor: MediaExtractor? = null
        var codec: MediaCodec? = null
        var pcmOutStream: BufferedOutputStream? = null
        var tempWriteBytes = 0L
        var tempFramesWritten = 0L
        var tempChannelsWritten = 1
        var pcmWriteBuf = ByteBuffer.allocate(0).order(ByteOrder.LITTLE_ENDIAN)
        var pcmWriteBytes = ByteArray(0)

        var mimeType: String? = null
        var codecName: String? = null
        var sampleRateHz = 0
        var channels = 0
        var pcmEncoding = AudioFormat.ENCODING_PCM_16BIT
        var containerDurationMs = -1L
        var decodedFrames = 0L
        var chunksProcessed = 0
        var dspWallNs = 0L
        var nativeMeter: NativeLufsMeter? = null
        var cancelled = false
        var timedOut = false
        var errorMsg: String? = null
        var peakTotalPssKb = 0
        var peakNativePssKb = 0
        var peakDalvikPssKb = 0
        var nextMemSampleFrame = 0L
        var memSampleIntervalFrames = 44100L * 5L

        // Streaming linear downsampler state (per-channel when preserveChannels=true).
        var resamplePos = 0.0
        var prevFrame = FloatArray(0)
        var hasPrevFrame = false

        fun sampleMemory() {
            val info = Debug.MemoryInfo()
            Debug.getMemoryInfo(info)
            if (info.totalPss > peakTotalPssKb) peakTotalPssKb = info.totalPss
            if (info.nativePss > peakNativePssKb) peakNativePssKb = info.nativePss
            if (info.dalvikPss > peakDalvikPssKb) peakDalvikPssKb = info.dalvikPss
        }

        fun ensureTempWriteCapacity(maxOutSamples: Int) {
            val neededBytes = maxOutSamples * 4
            if (pcmWriteBytes.size < neededBytes) {
                pcmWriteBytes = ByteArray(neededBytes)
                pcmWriteBuf = ByteBuffer.wrap(pcmWriteBytes).order(ByteOrder.LITTLE_ENDIAN)
            }
        }

        fun writeDownsampledPcm(interleaved: FloatArray, frameCount: Int, srcSr: Int, srcCh: Int) {
            val out = pcmOutStream ?: return
            if (frameCount <= 0 || srcSr <= 0 || srcCh <= 0) return
            val dstSr = targetSampleRateHz.coerceAtLeast(8000)
            val outCh = if (preserveChannels) srcCh else 1
            tempChannelsWritten = outCh
            val ratio = srcSr.toDouble() / dstSr.toDouble()
            val maxOutFrames = ((frameCount / ratio).toInt() + 4).coerceAtLeast(16)
            ensureTempWriteCapacity(maxOutFrames * outCh)
            pcmWriteBuf.clear()
            var writtenFramesHere = 0
            val invCh = 1.0f / srcCh.toFloat()
            if (prevFrame.size != outCh) {
                prevFrame = FloatArray(outCh)
                hasPrevFrame = false
            }

            var idx = 0
            while (idx < frameCount) {
                val base = idx * srcCh
                if (!hasPrevFrame) {
                    if (preserveChannels) {
                        for (c in 0 until outCh) {
                            val v = interleaved[base + c]
                            prevFrame[c] = if (v.isFinite()) v else 0f
                        }
                    } else {
                        var mono = 0f
                        for (c in 0 until srcCh) {
                            val v = interleaved[base + c]
                            mono += if (v.isFinite()) v else 0f
                        }
                        prevFrame[0] = mono * invCh
                    }
                    hasPrevFrame = true
                    while (resamplePos <= 0.0 && writtenFramesHere < maxOutFrames) {
                        for (c in 0 until outCh) {
                            pcmWriteBuf.putFloat(prevFrame[c])
                        }
                        writtenFramesHere++
                        resamplePos += ratio
                    }
                    resamplePos -= 1.0
                } else {
                    while (resamplePos <= 0.0 && writtenFramesHere < maxOutFrames) {
                        val frac = (1.0 + resamplePos).toFloat().coerceIn(0f, 1f)
                        if (preserveChannels) {
                            for (c in 0 until outCh) {
                                val raw = interleaved[base + c]
                                val cur = if (raw.isFinite()) raw else 0f
                                pcmWriteBuf.putFloat(prevFrame[c] + (cur - prevFrame[c]) * frac)
                            }
                        } else {
                            var mono = 0f
                            for (c in 0 until srcCh) {
                                val v = interleaved[base + c]
                                mono += if (v.isFinite()) v else 0f
                            }
                            val cur = mono * invCh
                            pcmWriteBuf.putFloat(prevFrame[0] + (cur - prevFrame[0]) * frac)
                        }
                        writtenFramesHere++
                        resamplePos += ratio
                    }
                    if (preserveChannels) {
                        for (c in 0 until outCh) {
                            val v = interleaved[base + c]
                            prevFrame[c] = if (v.isFinite()) v else 0f
                        }
                    } else {
                        var mono = 0f
                        for (c in 0 until srcCh) {
                            val v = interleaved[base + c]
                            mono += if (v.isFinite()) v else 0f
                        }
                        prevFrame[0] = mono * invCh
                    }
                    resamplePos -= 1.0
                }
                idx++
            }
            if (writtenFramesHere > 0) {
                val byteLen = writtenFramesHere * outCh * 4
                out.write(pcmWriteBytes, 0, byteLen)
                tempWriteBytes += byteLen
                tempFramesWritten += writtenFramesHere
            }
        }

        try {
            val file = File(filePath)
            if (!file.exists()) {
                throw IllegalArgumentException("File does not exist: $filePath")
            }
            if (file.length() == 0L) {
                throw IllegalStateException("File is empty (0 bytes)")
            }

            sampleMemory()

            extractor = MediaExtractor()
            extractor.setDataSource(filePath)

            var audioTrackIndex = -1
            var selectedFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    selectedFormat = fmt
                    mimeType = mime
                    break
                }
            }
            if (audioTrackIndex < 0 || selectedFormat == null || mimeType == null) {
                throw IllegalStateException("No supported audio track found in container")
            }

            extractor.selectTrack(audioTrackIndex)
            sampleRateHz = if (selectedFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                selectedFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                0
            }
            channels = if (selectedFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                selectedFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                0
            }
            if (selectedFormat.containsKey(MediaFormat.KEY_DURATION)) {
                containerDurationMs = selectedFormat.getLong(MediaFormat.KEY_DURATION) / 1000L
            }

            codec = MediaCodec.createDecoderByType(mimeType!!)
            codecName = codec.name
            codec.configure(selectedFormat, null, null, 0)
            codec.start()

            if (writeTempFile && tempOutputFile != null) {
                tempOutputFile.parentFile?.mkdirs()
                if (tempOutputFile.exists()) tempOutputFile.delete()
                pcmOutStream = BufferedOutputStream(FileOutputStream(tempOutputFile), 64 * 1024)
            }

            val bufferInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            var chunkFloatBuf = FloatArray(0)
            var chunkFramesBuffered = 0
            var chunkCapacityFrames = safeChunkFrames
            var lastProgressNs = SystemClock.elapsedRealtimeNanos()

            fun flushChunk() {
                if (chunkFramesBuffered <= 0) return
                val dspT0 = SystemClock.elapsedRealtimeNanos()
                if (computeNativeDsp) {
                    nativeMeter?.processInterleaved(chunkFloatBuf, chunkFramesBuffered)
                }
                if (writeTempFile) {
                    writeDownsampledPcm(chunkFloatBuf, chunkFramesBuffered, sampleRateHz, channels)
                }
                dspWallNs += SystemClock.elapsedRealtimeNanos() - dspT0
                chunksProcessed++
                chunkFramesBuffered = 0

                if (decodedFrames >= nextMemSampleFrame) {
                    sampleMemory()
                    nextMemSampleFrame = decodedFrames + memSampleIntervalFrames
                }
            }

            fun ensureFormatReady(fmt: MediaFormat) {
                if (fmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                    sampleRateHz = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                }
                if (fmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                    channels = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                }
                if (fmt.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                    pcmEncoding = fmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                } else {
                    pcmEncoding = AudioFormat.ENCODING_PCM_16BIT
                }
                val ch = channels.coerceAtLeast(1)
                if (chunkFloatBuf.size < chunkCapacityFrames * ch) {
                    chunkFloatBuf = FloatArray(chunkCapacityFrames * ch)
                }
                if (computeNativeDsp && sampleRateHz > 0) {
                    val current = nativeMeter
                    if (current == null || (decodedFrames == 0L && (current.sampleRateHz != sampleRateHz || current.channels != ch))) {
                        nativeMeter = NativeLufsMeter(sampleRateHz, ch)
                    }
                }
                memSampleIntervalFrames = (sampleRateHz.coerceAtLeast(1) * 5).toLong()
            }

            // Initialize from initial output format if already known.
            try {
                ensureFormatReady(codec.outputFormat)
            } catch (_: IllegalStateException) {
                // Will be refreshed on INFO_OUTPUT_FORMAT_CHANGED.
            }

            while (!outputDone) {
                val nowNs = SystemClock.elapsedRealtimeNanos()
                val elapsedMs = (nowNs - wallStartNs) / 1_000_000L
                if (cancelFlag.get() || (simulateCancelAfterMs > 0L && elapsedMs >= simulateCancelAfterMs)) {
                    cancelled = true
                    break
                }
                if (elapsedMs > timeoutMs || (nowNs - lastProgressNs) / 1_000_000L > timeoutMs) {
                    timedOut = true
                    errorMsg = "Decoder timed out after ${timeoutMs}ms"
                    break
                }

                if (!inputDone) {
                    val inIdx = codec.dequeueInputBuffer(DEQUEUE_TIMEOUT_US)
                    if (inIdx >= 0) {
                        val inBuf = codec.getInputBuffer(inIdx)
                        if (inBuf != null) {
                            inBuf.clear()
                            val sampleSize = extractor.readSampleData(inBuf, 0)
                            if (sampleSize < 0) {
                                codec.queueInputBuffer(
                                    inIdx,
                                    0,
                                    0,
                                    0L,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                )
                                inputDone = true
                            } else {
                                val ptsUs = extractor.sampleTime
                                codec.queueInputBuffer(inIdx, 0, sampleSize, ptsUs, 0)
                                extractor.advance()
                                lastProgressNs = SystemClock.elapsedRealtimeNanos()
                            }
                        }
                    }
                }

                val outIdx = codec.dequeueOutputBuffer(bufferInfo, DEQUEUE_TIMEOUT_US)
                when {
                    outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                        // Retry within timeout budget.
                    }
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        if (chunkFramesBuffered > 0) flushChunk()
                        ensureFormatReady(codec.outputFormat)
                        lastProgressNs = SystemClock.elapsedRealtimeNanos()
                    }
                    outIdx >= 0 -> {
                        lastProgressNs = SystemClock.elapsedRealtimeNanos()
                        if (bufferInfo.size > 0) {
                            val outBuf = codec.getOutputBuffer(outIdx)
                            if (outBuf != null) {
                                outBuf.position(bufferInfo.offset)
                                outBuf.limit(bufferInfo.offset + bufferInfo.size)
                                outBuf.order(ByteOrder.LITTLE_ENDIAN)

                                val ch = channels.coerceAtLeast(1)
                                val bps = bytesPerSampleForEncoding(pcmEncoding)
                                if (bps <= 0) {
                                    throw UnsupportedOperationException(
                                        "Unsupported PCM encoding: ${encodingName(pcmEncoding)}"
                                    )
                                }
                                if (chunkFloatBuf.size < chunkCapacityFrames * ch) {
                                    chunkFloatBuf = FloatArray(chunkCapacityFrames * ch)
                                }
                                if (computeNativeDsp && nativeMeter == null && sampleRateHz > 0) {
                                    nativeMeter = NativeLufsMeter(sampleRateHz, ch)
                                }

                                val frameBytes = bps * ch
                                val framesInBuf = bufferInfo.size / frameBytes
                                var readFrame = 0
                                while (readFrame < framesInBuf) {
                                    val space = chunkCapacityFrames - chunkFramesBuffered
                                    val copyFrames = minOf(space, framesInBuf - readFrame)
                                    val dstOffset = chunkFramesBuffered * ch
                                    val totalSamples = copyFrames * ch
                                    decodeSamplesToFloat(outBuf, pcmEncoding, chunkFloatBuf, dstOffset, totalSamples)
                                    chunkFramesBuffered += copyFrames
                                    decodedFrames += copyFrames
                                    readFrame += copyFrames
                                    if (chunkFramesBuffered >= chunkCapacityFrames) {
                                        flushChunk()
                                    }
                                }
                            }
                        }
                        codec.releaseOutputBuffer(outIdx, false)
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            outputDone = true
                        }
                    }
                }
            }

            if (!cancelled && !timedOut) {
                flushChunk()
                pcmOutStream?.flush()
            }
            sampleMemory()
        } catch (t: Throwable) {
            errorMsg = "${t.javaClass.simpleName}: ${t.message ?: "decode error"}"
        } finally {
            try {
                pcmOutStream?.close()
            } catch (_: Throwable) {
            }
            if ((cancelled || timedOut || errorMsg != null) && tempOutputFile != null && tempOutputFile.exists()) {
                tempOutputFile.delete()
            }
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            try {
                codec?.release()
            } catch (_: Throwable) {
            }
            try {
                extractor?.release()
            } catch (_: Throwable) {
            }
        }

        val totalWallNs = SystemClock.elapsedRealtimeNanos() - wallStartNs
        val totalWallMs = totalWallNs / 1_000_000.0
        val dspWallMs = dspWallNs / 1_000_000.0
        val decodeOnlyMs = (totalWallMs - dspWallMs).coerceAtLeast(0.0)
        val cpuDeltaMs = (Process.getElapsedCpuTime() - cpuStartMs).coerceAtLeast(0L)
        val decodedDurationMs = if (sampleRateHz > 0) {
            decodedFrames * 1000.0 / sampleRateHz.toDouble()
        } else {
            0.0
        }
        val rtfDecode = if (decodeOnlyMs > 0.0) decodedDurationMs / decodeOnlyMs else 0.0
        val rtfTotal = if (totalWallMs > 0.0) decodedDurationMs / totalWallMs else 0.0
        val ok = !cancelled && !timedOut && errorMsg == null && decodedFrames > 0L

        val result = mutableMapOf<String, Any?>(
            "ok" to ok,
            "filePath" to filePath,
            "mode" to mode,
            "mimeType" to mimeType,
            "codecName" to codecName,
            "sampleRateHz" to sampleRateHz,
            "channels" to channels,
            "pcmEncoding" to pcmEncoding,
            "pcmEncodingName" to encodingName(pcmEncoding),
            "bitDepth" to bitDepthForEncoding(pcmEncoding),
            "containerDurationMs" to containerDurationMs,
            "decodedFrames" to decodedFrames,
            "decodedDurationMs" to decodedDurationMs,
            "chunkFrames" to safeChunkFrames,
            "chunksProcessed" to chunksProcessed,
            "decodeWallMs" to decodeOnlyMs,
            "dspOrWriteWallMs" to dspWallMs,
            "totalWallMs" to totalWallMs,
            "cpuTimeMs" to cpuDeltaMs,
            "cpuApproxRatio" to if (totalWallMs > 0.0) cpuDeltaMs.toDouble() / totalWallMs else 0.0,
            "rtfDecode" to rtfDecode,
            "rtfTotal" to rtfTotal,
            "peakTotalPssKb" to peakTotalPssKb,
            "peakNativePssKb" to peakNativePssKb,
            "peakDalvikPssKb" to peakDalvikPssKb,
            "tempPcmPath" to if (ok && writeTempFile && tempOutputFile != null && tempOutputFile.exists()) {
                tempOutputFile.absolutePath
            } else {
                null
            },
            "tempPcmSampleRateHz" to if (writeTempFile) targetSampleRateHz.coerceAtLeast(8000) else null,
            "tempPcmChannels" to if (writeTempFile) tempChannelsWritten else null,
            "tempPcmFrames" to if (writeTempFile) tempFramesWritten else 0L,
            "tempPcmBytes" to if (writeTempFile) tempWriteBytes else 0L,
            "tempFileCleanedUp" to if (tempOutputFile != null) !tempOutputFile.exists() else true,
            "cancelled" to cancelled,
            "timedOut" to timedOut,
            "sdkInt" to Build.VERSION.SDK_INT,
            "error" to errorMsg,
        )
        if (computeNativeDsp && nativeMeter != null) {
            result["nativeDsp"] = nativeMeter!!.finalizeResult()
        }
        return result
    }

    private fun decodeSamplesToFloat(
        buf: ByteBuffer,
        encoding: Int,
        dst: FloatArray,
        dstOffset: Int,
        count: Int,
    ) {
        when (encoding) {
            AudioFormat.ENCODING_PCM_16BIT -> {
                val scale = 1.0f / 32768.0f
                for (i in 0 until count) {
                    dst[dstOffset + i] = buf.short.toFloat() * scale
                }
            }
            AudioFormat.ENCODING_PCM_FLOAT -> {
                for (i in 0 until count) {
                    val v = buf.float
                    dst[dstOffset + i] = if (v.isFinite()) v else 0f
                }
            }
            PCM_8BIT -> {
                val scale = 1.0f / 128.0f
                for (i in 0 until count) {
                    val u = buf.get().toInt() and 0xFF
                    dst[dstOffset + i] = (u - 128).toFloat() * scale
                }
            }
            PCM_24BIT_PACKED -> {
                val scale = 1.0f / 8388608.0f
                for (i in 0 until count) {
                    val b0 = buf.get().toInt() and 0xFF
                    val b1 = buf.get().toInt() and 0xFF
                    val b2 = buf.get().toInt() // sign-extended MSB
                    val sample = (b2 shl 16) or (b1 shl 8) or b0
                    dst[dstOffset + i] = sample.toFloat() * scale
                }
            }
            PCM_32BIT -> {
                val scale = 1.0f / 2147483648.0f
                for (i in 0 until count) {
                    dst[dstOffset + i] = buf.int.toFloat() * scale
                }
            }
            else -> throw UnsupportedOperationException("Unsupported PCM encoding: $encoding")
        }
    }
}
