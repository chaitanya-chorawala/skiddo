package dev.skiddo.poc.skiddo_pcm_dsp_poc

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sqrt
import kotlin.math.tan

/**
 * Streaming ITU-R BS.1770-4 compatible K-weighting + dual-stage gating loudness
 * meter, plus sample-peak and mono RMS accumulators.
 *
 * Bounded memory: retains only one Double per 100 ms gating block (~8 B * 10 * sec).
 * Note: Computes SAMPLE peak (max |x|), NOT oversampled true peak.
 */
class NativeLufsMeter(
    val sampleRateHz: Int,
    val channels: Int,
) {
    private val safeChannels = channels.coerceAtLeast(1)
    private val blockFrames = (sampleRateHz * 0.400).toInt().coerceAtLeast(1)
    private val subBlockCount = 4
    private val subBlockFrames = (blockFrames / subBlockCount).coerceAtLeast(1)

    // Pre-filter (high shelf) and RLB weighting (high-pass) biquad coefficients.
    private val stage1: BiquadCoeffs = computePreFilter(sampleRateHz.toDouble())
    private val stage2: BiquadCoeffs = computeRlbFilter(sampleRateHz.toDouble())

    // Per-channel Direct Form II Transposed filter states.
    private val s1z1 = DoubleArray(safeChannels)
    private val s1z2 = DoubleArray(safeChannels)
    private val s2z1 = DoubleArray(safeChannels)
    private val s2z2 = DoubleArray(safeChannels)

    // Per-channel BS.1770 gain weight G_i (0.0 for LFE in 5.1 layout).
    private val channelWeights = DoubleArray(safeChannels) { ch ->
        when {
            safeChannels == 6 && ch == 3 -> 0.0 // LFE
            safeChannels >= 5 && (ch == 4 || ch == 5) -> 1.41
            else -> 1.0
        }
    }

    // Ring buffer of the last 4 sub-block (100 ms) weighted mean-square sums.
    private val subBlockSqSums = DoubleArray(subBlockCount)
    private var subBlockCursor = 0
    private var subBlockFilled = 0
    private var curSubBlockSum = 0.0
    private var curSubBlockCount = 0

    // One scalar z = sum(G_i * z_i) per completed 400 ms block (100 ms hop).
    private val blockPowers = ArrayList<Double>(2560)

    var totalFrames: Long = 0L
        private set
    var samplePeak: Double = 0.0
        private set
    private var monoSumSq: Double = 0.0

    fun processInterleaved(pcm: FloatArray, frameCount: Int) {
        val chCount = safeChannels
        val invCh = 1.0 / chCount.toDouble()
        for (f in 0 until frameCount) {
            val base = f * chCount
            var monoSample = 0.0
            var frameWeightedSq = 0.0
            for (ch in 0 until chCount) {
                val raw = pcm[base + ch].toDouble()
                val x = if (raw.isFinite()) raw else 0.0
                val ax = abs(x)
                if (ax > samplePeak) samplePeak = ax
                monoSample += x

                val w = channelWeights[ch]
                if (w > 0.0) {
                    val y1 = stage1.b0 * x + s1z1[ch]
                    s1z1[ch] = stage1.b1 * x - stage1.a1 * y1 + s1z2[ch]
                    s1z2[ch] = stage1.b2 * x - stage1.a2 * y1

                    val y2 = stage2.b0 * y1 + s2z1[ch]
                    s2z1[ch] = stage2.b1 * y1 - stage2.a1 * y2 + s2z2[ch]
                    s2z2[ch] = stage2.b2 * y1 - stage2.a2 * y2

                    frameWeightedSq += w * y2 * y2
                }
            }
            val mono = monoSample * invCh
            monoSumSq += mono * mono
            curSubBlockSum += frameWeightedSq
            curSubBlockCount++
            totalFrames++

            if (curSubBlockCount >= subBlockFrames) {
                subBlockSqSums[subBlockCursor] = curSubBlockSum / curSubBlockCount.toDouble()
                subBlockCursor = (subBlockCursor + 1) % subBlockCount
                if (subBlockFilled < subBlockCount) {
                    subBlockFilled++
                }
                if (subBlockFilled == subBlockCount) {
                    var sum = 0.0
                    for (k in 0 until subBlockCount) sum += subBlockSqSums[k]
                    blockPowers.add(sum / subBlockCount.toDouble())
                }
                curSubBlockSum = 0.0
                curSubBlockCount = 0
            }
        }
    }

    fun finalizeResult(): Map<String, Any?> {
        val rms = if (totalFrames > 0L) sqrt(monoSumSq / totalFrames.toDouble()) else 0.0
        val rmsDb = if (rms > 1e-12) 20.0 * log10(rms) else -120.0
        val peakDb = if (samplePeak > 1e-12) 20.0 * log10(samplePeak) else -120.0

        val lufsStatus: String
        val lufs: Double?
        if (totalFrames < blockFrames || blockPowers.isEmpty()) {
            lufsStatus = "insufficient_duration"
            lufs = null
        } else {
            val absThreshPower = 10.0.pow((-70.0 + 0.691) / 10.0)
            var absSum = 0.0
            var absCount = 0
            for (p in blockPowers) {
                if (p > absThreshPower) {
                    absSum += p
                    absCount++
                }
            }
            if (absCount == 0) {
                lufsStatus = "gated_silence"
                lufs = null
            } else {
                val ungatedLufs = -0.691 + 10.0 * log10(absSum / absCount.toDouble())
                val relThreshLufs = ungatedLufs - 10.0
                val relThreshPower = 10.0.pow((relThreshLufs + 0.691) / 10.0)
                var relSum = 0.0
                var relCount = 0
                for (p in blockPowers) {
                    if (p > absThreshPower && p > relThreshPower) {
                        relSum += p
                        relCount++
                    }
                }
                if (relCount == 0) {
                    lufsStatus = "gated_silence"
                    lufs = null
                } else {
                    lufsStatus = "ok"
                    lufs = -0.691 + 10.0 * log10(relSum / relCount.toDouble())
                }
            }
        }

        return mapOf(
            "samplePeak" to samplePeak,
            "samplePeakDb" to peakDb,
            "rms" to rms,
            "rmsDb" to rmsDb,
            "lufs" to lufs,
            "lufsStatus" to lufsStatus,
            "gatingBlockCount" to blockPowers.size,
            "totalFrames" to totalFrames,
            "note" to "sample_peak_not_true_peak",
        )
    }

    private data class BiquadCoeffs(
        val b0: Double,
        val b1: Double,
        val b2: Double,
        val a1: Double,
        val a2: Double,
    )

    companion object {
        // Exact ITU-R BS.1770-4 analog prototype parameters (same constants as pyloudnorm).
        private fun computePreFilter(fs: Double): BiquadCoeffs {
            val db = 3.999843853973347
            val f0 = 1681.974450955533
            val q = 0.7071752369554196
            val k = tan(PI * f0 / fs)
            val vh = 10.0.pow(db / 20.0)
            val vb = vh.pow(0.4996667741545416)
            val a0 = 1.0 + k / q + k * k
            return BiquadCoeffs(
                b0 = (vh + vb * k / q + k * k) / a0,
                b1 = 2.0 * (k * k - vh) / a0,
                b2 = (vh - vb * k / q + k * k) / a0,
                a1 = 2.0 * (k * k - 1.0) / a0,
                a2 = (1.0 - k / q + k * k) / a0,
            )
        }

        private fun computeRlbFilter(fs: Double): BiquadCoeffs {
            val f0 = 38.13547087602444
            val q = 0.5003270373238773
            val k = tan(PI * f0 / fs)
            val denom = 1.0 + k / q + k * k
            return BiquadCoeffs(
                b0 = 1.0,
                b1 = -2.0,
                b2 = 1.0,
                a1 = 2.0 * (k * k - 1.0) / denom,
                a2 = (1.0 - k / q + k * k) / denom,
            )
        }
    }
}
