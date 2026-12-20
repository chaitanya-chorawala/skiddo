import 'dart:math' as math;
import 'dart:typed_data';

import 'pcm_models.dart';

/// Heuristic candidate high-energy / hook region detector combining:
/// - 0.35 * normalized repetition score (cosine SSM off-diagonal similarity)
/// - 0.25 * normalized RMS energy
/// - 0.15 * normalized onset activity
/// - 0.15 * normalized mid-band spectral richness
/// - 0.10 * structural boundary alignment (diagonal checkerboard novelty)
///
/// Exploratory baseline only — not validated on real multi-genre corpora.
class HookHeuristic {
  const HookHeuristic._();

  static List<HookCandidate> detect({
    required RmsPeakSummary rmsPeak,
    required SpectralFeaturesSummary spectral,
    required double durationSec,
    int maxCandidates = 3,
  }) {
    final secCount = math.min(
      spectral.chromaSecondCount,
      math.max(1, durationSec.floor()),
    );
    if (secCount < 6) return const <HookCandidate>[];

    // Window length: 20 s for tracks >= 60 s, scaled down cleanly for shorter clips.
    final windowSec = durationSec >= 60.0
        ? 20
        : math.max(4, (durationSec * 0.28).round());
    if (secCount <= windowSec) {
      return const <HookCandidate>[];
    }

    // Pool per-frame RMS, onset, and mid-energy into 1-second arrays.
    final secRms = _poolFramesToSeconds(
      rmsPeak.frameRms,
      durationSec,
      secCount,
    );
    final secOnset = _poolFramesToSeconds(
      spectral.onsetEnvelope,
      durationSec,
      secCount,
    );
    final secMid = _poolFramesToSeconds(
      spectral.frameMidEnergy,
      durationSec,
      secCount,
    );

    final normRms = _minMaxNormalize(secRms);
    final normOnset = _minMaxNormalize(secOnset);
    final normMid = _minMaxNormalize(secMid);

    // Build 1-second L2-normalized feature vectors (12 chroma + scaled energy)
    // and compute repetition + novelty directly from cosine SSM.
    final ssm = Float32List(secCount * secCount);
    final chroma = spectral.chromaSeconds;
    for (var i = 0; i < secCount; i++) {
      for (var j = i; j < secCount; j++) {
        var dot = 0.0;
        final offI = i * 12;
        final offJ = j * 12;
        for (var p = 0; p < 12; p++) {
          dot += chroma[offI + p] * chroma[offJ + p];
        }
        // Include energy closeness so quiet verse and loud chorus stay separated.
        final eSim = 1.0 - (normRms[i] - normRms[j]).abs();
        final sim = (0.7 * dot + 0.3 * eSim).clamp(0.0, 1.0);
        ssm[i * secCount + j] = sim;
        ssm[j * secCount + i] = sim;
      }
    }

    // Repetition score per second: mean of top-K off-diagonal similarities
    // separated by at least 8 seconds so self-neighborhood isn't counted.
    final minRepGap = math.min(8, math.max(2, windowSec ~/ 2));
    final rawRep = Float32List(secCount);
    for (var i = 0; i < secCount; i++) {
      final rowOff = i * secCount;
      var bestSum = 0.0;
      var bestCount = 0;
      for (var j = 0; j < secCount; j++) {
        if ((i - j).abs() < minRepGap) continue;
        final s = ssm[rowOff + j];
        if (s > 0.72) {
          bestSum += s;
          bestCount++;
        }
      }
      rawRep[i] = bestCount > 0
          ? bestSum /
                math.max(1, math.min(bestCount, secCount)) *
                math.min(1.0, bestCount / 10.0)
          : 0.0;
    }
    final normRep = _minMaxNormalize(rawRep);

    // Checkerboard novelty along the diagonal for boundary alignment.
    final halfK = math.min(4, math.max(2, secCount ~/ 12));
    final rawNov = Float32List(secCount);
    for (var t = halfK; t < secCount - halfK; t++) {
      var same = 0.0;
      var diff = 0.0;
      for (var a = -halfK; a < halfK; a++) {
        for (var b = -halfK; b < halfK; b++) {
          final v = ssm[(t + a) * secCount + (t + b)];
          if ((a < 0 && b < 0) || (a >= 0 && b >= 0)) {
            same += v;
          } else {
            diff += v;
          }
        }
      }
      rawNov[t] = math.max(0.0, (same - diff) / (halfK * halfK * 4));
    }
    final normNov = _minMaxNormalize(rawNov);

    // Slide candidate window over seconds with edge penalty for extreme intro/outro.
    final scored = <HookCandidate>[];
    final maxStart = secCount - windowSec;
    for (var start = 0; start <= maxStart; start++) {
      final end = start + windowSec;
      var repS = 0.0;
      var rmsS = 0.0;
      var onsetS = 0.0;
      var midS = 0.0;
      for (var t = start; t < end; t++) {
        repS += normRep[t];
        rmsS += normRms[t];
        onsetS += normOnset[t];
        midS += normMid[t];
      }
      repS /= windowSec;
      rmsS /= windowSec;
      onsetS /= windowSec;
      midS /= windowSec;
      final boundS = normNov[start];

      var score =
          0.35 * repS +
          0.25 * rmsS +
          0.15 * onsetS +
          0.15 * midS +
          0.10 * boundS;

      if (durationSec >= 60.0) {
        if (start < 5) score *= 0.85;
        if (end > secCount - 5) score *= 0.85;
      }

      final tags = <String>[];
      if (repS >= 0.6) tags.add('high_repetition');
      if (rmsS >= 0.65) tags.add('high_energy');
      if (onsetS >= 0.6) tags.add('strong_transients');
      if (midS >= 0.65) tags.add('rich_midrange');
      if (boundS >= 0.5) tags.add('section_boundary');

      scored.add(
        HookCandidate(
          startMs: start * 1000,
          endMs: end * 1000,
          score: score.clamp(0.0, 1.0),
          confidence: score.clamp(0.0, 1.0),
          energyScore: rmsS,
          repetitionScore: repS,
          onsetScore: onsetS,
          midScore: midS,
          boundaryScore: boundS,
          reasonTags: tags,
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    // Non-maximum suppression: reject overlapping windows.
    final selected = <HookCandidate>[];
    for (final c in scored) {
      final overlaps = selected.any(
        (s) => c.startMs < s.endMs && c.endMs > s.startMs,
      );
      if (!overlaps) {
        selected.add(c);
        if (selected.length >= maxCandidates) break;
      }
    }
    return selected;
  }

  static Float32List _poolFramesToSeconds(
    Float32List frames,
    double durationSec,
    int secCount,
  ) {
    final out = Float32List(secCount);
    if (frames.isEmpty || durationSec <= 0.0) return out;
    final fps = frames.length / durationSec;
    for (var s = 0; s < secCount; s++) {
      final lo = math.max(0, (s * fps).floor());
      final hi = math.min(frames.length, ((s + 1) * fps).ceil());
      if (hi <= lo) continue;
      var sum = 0.0;
      for (var i = lo; i < hi; i++) {
        final v = frames[i];
        sum += v.isFinite ? v : 0.0;
      }
      out[s] = sum / (hi - lo);
    }
    return out;
  }

  static Float32List _minMaxNormalize(Float32List arr) {
    final n = arr.length;
    final out = Float32List(n);
    if (n == 0) return out;
    var minV = arr[0];
    var maxV = arr[0];
    for (var i = 1; i < n; i++) {
      if (arr[i] < minV) minV = arr[i];
      if (arr[i] > maxV) maxV = arr[i];
    }
    final range = maxV - minV;
    if (range < 1e-8) {
      return out;
    }
    final inv = 1.0 / range;
    for (var i = 0; i < n; i++) {
      out[i] = ((arr[i] - minV) * inv).clamp(0.0, 1.0);
    }
    return out;
  }
}
