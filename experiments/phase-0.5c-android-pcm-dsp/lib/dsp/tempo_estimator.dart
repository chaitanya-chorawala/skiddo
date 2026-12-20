import 'dart:math' as math;
import 'dart:typed_data';

import 'pcm_models.dart';

/// Exploratory autocorrelation tempogram tempo (BPM) estimator over the onset
/// strength envelope in `[minBpm, maxBpm]` (default `60–180 BPM`).
///
/// Limitations: susceptible to half/double-time octave ambiguity, rubbed/ambient
/// passages, and tempo drift. Confidence reflects normalized peak-to-mean
/// autocorrelation strength rather than calibrated probability.
class TempoEstimator {
  const TempoEstimator._();

  static TempoEstimate estimate({
    required Float32List onsetEnvelope,
    required double frameRateHz,
    double minBpm = 60.0,
    double maxBpm = 180.0,
  }) {
    final n = onsetEnvelope.length;
    if (frameRateHz <= 0.0 || n < (frameRateHz * 4.0).round()) {
      return const TempoEstimate(
        bpm: null,
        confidence: 0.0,
        lagPeakRatio: 0.0,
        status: 'insufficient_duration',
        note: 'Need >= 4 s of onset envelope for exploratory BPM estimate.',
      );
    }

    var mean = 0.0;
    var maxVal = 0.0;
    for (var i = 0; i < n; i++) {
      final v = onsetEnvelope[i].isFinite ? onsetEnvelope[i] : 0.0;
      mean += v;
      if (v > maxVal) maxVal = v;
    }
    mean /= n;

    var varSum = 0.0;
    for (var i = 0; i < n; i++) {
      final d = (onsetEnvelope[i].isFinite ? onsetEnvelope[i] : 0.0) - mean;
      varSum += d * d;
    }
    final std = math.sqrt(varSum / n);
    if (maxVal < 1e-4 || std < 1e-4) {
      return const TempoEstimate(
        bpm: null,
        confidence: 0.0,
        lagPeakRatio: 0.0,
        status: 'low_onset_activity',
        note: 'Insufficient transient variance (silence or steady tone).',
      );
    }

    // Zero-mean onset envelope for cleaner autocorrelation peaks.
    final centered = Float64List(n);
    for (var i = 0; i < n; i++) {
      final v = onsetEnvelope[i].isFinite ? onsetEnvelope[i] : 0.0;
      centered[i] = math.max(0.0, v - mean * 0.5);
    }

    final minLag = math.max(2, (60.0 * frameRateHz / maxBpm).floor());
    final maxLag = math.min(n ~/ 2, (60.0 * frameRateHz / minBpm).ceil());
    if (maxLag <= minLag + 2) {
      return const TempoEstimate(
        bpm: null,
        confidence: 0.0,
        lagPeakRatio: 0.0,
        status: 'insufficient_duration',
        note: 'Lag range too small for BPM search.',
      );
    }

    final lagCount = maxLag - minLag + 1;
    final rawAcf = Float64List(lagCount);
    final weightedAcf = Float64List(lagCount);
    var sumPosAcf = 0.0;
    var bestIdx = 0;
    var bestWeighted = -1.0;

    for (var li = 0; li < lagCount; li++) {
      final lag = minLag + li;
      final pairs = n - lag;
      var acc = 0.0;
      for (var i = 0; i < pairs; i++) {
        acc += centered[i] * centered[i + lag];
      }
      final acf = acc / pairs;
      rawAcf[li] = acf;
      if (acf > 0.0) sumPosAcf += acf;

      // Mild log-normal prior around 120 BPM to discourage extreme octave jumps.
      final bpm = 60.0 * frameRateHz / lag;
      final logDist = math.log(bpm / 120.0) / math.ln2;
      final prior = math.exp(-0.5 * (logDist / 0.9) * (logDist / 0.9));
      final w = acf * prior;
      weightedAcf[li] = w;
      if (w > bestWeighted) {
        bestWeighted = w;
        bestIdx = li;
      }
    }

    final meanAcf = sumPosAcf / math.max(1, lagCount);
    final bestRaw = rawAcf[bestIdx];
    final lagPeakRatio = meanAcf > 1e-12 ? bestRaw / meanAcf : 0.0;

    // Parabolic sub-frame refinement on raw ACF around the selected peak.
    var refinedLag = (minLag + bestIdx).toDouble();
    if (bestIdx > 0 && bestIdx < lagCount - 1) {
      final y0 = rawAcf[bestIdx - 1];
      final y1 = rawAcf[bestIdx];
      final y2 = rawAcf[bestIdx + 1];
      final denom = 2.0 * (y0 - 2.0 * y1 + y2);
      if (denom.abs() > 1e-12) {
        final delta = ((y0 - y2) / denom).clamp(-0.5, 0.5);
        refinedLag += delta;
      }
    }

    final bpm = (60.0 * frameRateHz / refinedLag).clamp(minBpm, maxBpm);
    final confidence = ((lagPeakRatio - 1.0) / 3.0).clamp(0.0, 1.0);

    return TempoEstimate(
      bpm: bpm,
      confidence: confidence,
      lagPeakRatio: lagPeakRatio,
      status: 'ok',
      note: 'Exploratory autocorrelation estimate; octave ambiguity possible.',
    );
  }
}
