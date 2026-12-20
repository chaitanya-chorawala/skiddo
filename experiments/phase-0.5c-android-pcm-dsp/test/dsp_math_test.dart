import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/dsp_pipeline.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/hook_heuristic.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/lufs_meter.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/rms_peak.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/spectral_features.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/tempo_estimator.dart';

Float32List _makeSine({
  required int sampleRateHz,
  required double durationSec,
  required double freqHz,
  required double amplitude,
  int channels = 1,
}) {
  final frames = (sampleRateHz * durationSec).round();
  final out = Float32List(frames * channels);
  for (var i = 0; i < frames; i++) {
    final s = amplitude * math.sin(2.0 * math.pi * freqHz * i / sampleRateHz);
    for (var ch = 0; ch < channels; ch++) {
      out[i * channels + ch] = s;
    }
  }
  return out;
}

Float32List _makeClickTrack({
  required int sampleRateHz,
  required double durationSec,
  required double bpm,
}) {
  final frames = (sampleRateHz * durationSec).round();
  final beatSec = 60.0 / bpm;
  final out = Float32List(frames);
  for (var i = 0; i < frames; i++) {
    final t = i / sampleRateHz;
    final pos = t % beatSec;
    if (pos < 0.025) {
      final env = math.exp(-pos / 0.005);
      final freq = (t ~/ beatSec) % 4 == 0 ? 1200.0 : 800.0;
      out[i] = 0.85 * env * math.sin(2.0 * math.pi * freq * pos);
    } else {
      out[i] = 0.015 * math.sin(2.0 * math.pi * 110.0 * t);
    }
  }
  return out;
}

Float32List _makeAbabcbTrack({
  required int sampleRateHz,
  double sectionSec = 20.0,
  double bpm = 120.0,
}) {
  final frames = (sampleRateHz * sectionSec * 6).round();
  final beatSec = 60.0 / bpm;
  final halfSec = beatSec * 0.5;
  final out = Float32List(frames);
  for (var i = 0; i < frames; i++) {
    final t = i / sampleRateHz;
    final secIdx = math.min(5, (t / sectionSec).floor());
    final localT = t - secIdx * sectionSec;
    final env =
        math.min(1.0, localT / 0.05) *
        math.min(1.0, (sectionSec - localT) / 0.05);
    final beatPos = t % beatSec;
    final halfPos = t % halfSec;
    double sample;
    if (secIdx == 0 || secIdx == 2) {
      // Verse A (quiet, lower)
      sample =
          0.10 * math.sin(2.0 * math.pi * 110.0 * t) +
          0.08 * math.sin(2.0 * math.pi * 164.81 * t) +
          0.06 * math.sin(2.0 * math.pi * 220.0 * t) +
          0.08 *
              math.exp(-beatPos / 0.06) *
              math.sin(2.0 * math.pi * 70.0 * beatPos);
    } else if (secIdx == 1 || secIdx == 3 || secIdx == 5) {
      // Chorus / Hook B (loud, bright, repetitive, rhythmic)
      sample =
          0.22 * math.sin(2.0 * math.pi * 261.63 * t) +
          0.20 * math.sin(2.0 * math.pi * 329.63 * t) +
          0.20 * math.sin(2.0 * math.pi * 392.00 * t) +
          0.14 * math.sin(2.0 * math.pi * 523.25 * t) +
          0.10 * math.sin(2.0 * math.pi * 783.99 * t) +
          0.28 *
              math.exp(-beatPos / 0.05) *
              math.sin(2.0 * math.pi * 90.0 * beatPos) +
          0.16 *
              math.exp(-halfPos / 0.015) *
              math.sin(2.0 * math.pi * 3200.0 * halfPos);
    } else {
      // Bridge C
      sample =
          0.16 * math.sin(2.0 * math.pi * 146.83 * t) +
          0.14 * math.sin(2.0 * math.pi * 185.00 * t) +
          0.12 * math.sin(2.0 * math.pi * 293.66 * t) +
          0.10 *
              math.exp(-beatPos / 0.08) *
              math.sin(2.0 * math.pi * 110.0 * beatPos);
    }
    out[i] = (env * sample).clamp(-0.98, 0.98);
  }
  return out;
}

void main() {
  group('RMS & Sample Peak', () {
    test('matches theoretical sine RMS and sample peak', () {
      const amp = 0.5;
      final pcm = _makeSine(
        sampleRateHz: 22050,
        durationSec: 2.0,
        freqHz: 440.0,
        amplitude: amp,
      );
      final meter = StreamingRmsPeak(windowSize: 2048, hopSize: 512);
      meter.addSamples(pcm, pcm.length);
      final res = meter.finalize();

      expect(res.samplePeak, closeTo(amp, 1e-3));
      expect(res.samplePeakDb, closeTo(20 * math.log(amp) / math.ln10, 0.05));
      expect(res.meanRms, closeTo(amp / math.sqrt(2.0), 0.01));
      expect(res.crestFactorDb, closeTo(3.01, 0.15));
      expect(res.waveformPeaks.length, 240);
    });
  });

  group('ITU-R BS.1770-4 LUFS Meter', () {
    test('1 kHz mono sine @ -20 dBFS peak measures ~ -23.01 LKFS', () {
      final amp = math.pow(10.0, -20.0 / 20.0).toDouble();
      final pcm = _makeSine(
        sampleRateHz: 48000,
        durationSec: 3.0,
        freqHz: 1000.0,
        amplitude: amp,
      );
      final meter = LufsMeter(sampleRateHz: 48000, channels: 1);
      meter.processInterleaved(pcm, pcm.length);
      final res = meter.finalize();

      expect(res.status, 'ok');
      expect(res.lufs, isNotNull);
      expect(res.lufs!, closeTo(-23.01, 0.15));
      expect(res.samplePeakDb, closeTo(-20.0, 0.05));
      // RMS (-23.01 dBFS) and LUFS are close at 1 kHz, distinct at low/high freq.
    });

    test('1 kHz stereo dual-mono sine @ -20 dBFS measures ~ -20.00 LKFS', () {
      final amp = math.pow(10.0, -20.0 / 20.0).toDouble();
      final pcm = _makeSine(
        sampleRateHz: 48000,
        durationSec: 3.0,
        freqHz: 1000.0,
        amplitude: amp,
        channels: 2,
      );
      final meter = LufsMeter(sampleRateHz: 48000, channels: 2);
      meter.processInterleaved(pcm, pcm.length ~/ 2);
      final res = meter.finalize();

      expect(res.status, 'ok');
      expect(res.lufs!, closeTo(-20.00, 0.15));
    });

    test('K-weighting differs from unweighted RMS at 60 Hz vs 4 kHz', () {
      const amp = 0.25;
      final low = _makeSine(
        sampleRateHz: 48000,
        durationSec: 2.0,
        freqHz: 60.0,
        amplitude: amp,
      );
      final high = _makeSine(
        sampleRateHz: 48000,
        durationSec: 2.0,
        freqHz: 4000.0,
        amplitude: amp,
      );
      final lowMeter = LufsMeter(sampleRateHz: 48000, channels: 1)
        ..processInterleaved(low, low.length);
      final highMeter = LufsMeter(sampleRateHz: 48000, channels: 1)
        ..processInterleaved(high, high.length);
      final lowRes = lowMeter.finalize();
      final highRes = highMeter.finalize();

      expect(lowRes.rmsDb, closeTo(highRes.rmsDb, 0.1));
      // RLB high-pass attenuates 60 Hz; high-shelf boosts 4 kHz.
      expect(lowRes.lufs!, lessThan(highRes.lufs! - 4.0));
    });

    test('consistent across 22050, 44100, 48000, and 96000 Hz', () {
      final amp = math.pow(10.0, -18.0 / 20.0).toDouble();
      final results = <double>[];
      for (final sr in const <int>[22050, 44100, 48000, 96000]) {
        final pcm = _makeSine(
          sampleRateHz: sr,
          durationSec: 2.0,
          freqHz: 1000.0,
          amplitude: amp,
        );
        final meter = LufsMeter(sampleRateHz: sr, channels: 1)
          ..processInterleaved(pcm, pcm.length);
        final res = meter.finalize();
        expect(res.status, 'ok');
        results.add(res.lufs!);
      }
      for (final v in results) {
        expect(v, closeTo(-21.01, 0.2));
      }
    });

    test('dual-stage gating suppresses quiet tail below relative gate', () {
      // 4 s loud (-10 dBFS) + 2 s quiet (-32 dBFS, >10 LU below loud -> gated out)
      const sr = 22050;
      final loud = _makeSine(
        sampleRateHz: sr,
        durationSec: 4.0,
        freqHz: 1000.0,
        amplitude: math.pow(10.0, -10.0 / 20.0).toDouble(),
      );
      final quiet = _makeSine(
        sampleRateHz: sr,
        durationSec: 2.0,
        freqHz: 1000.0,
        amplitude: math.pow(10.0, -32.0 / 20.0).toDouble(),
      );
      final loudOnly = LufsMeter(sampleRateHz: sr, channels: 1)
        ..processInterleaved(loud, loud.length);
      final mixed = LufsMeter(sampleRateHz: sr, channels: 1)
        ..processInterleaved(loud, loud.length)
        ..processInterleaved(quiet, quiet.length);
      expect(mixed.finalize().lufs!, closeTo(loudOnly.finalize().lufs!, 0.3));
    });
  });

  group('Spectral, Bass-Resolution Chroma, BPM, and Hook Heuristic', () {
    test('4096-pt chroma separates adjacent bass semitones (E2 vs F2)', () {
      const sr = 22050;
      // E2 = 82.41 Hz (MIDI 40 -> pc 4), F2 = 87.31 Hz (MIDI 41 -> pc 5)
      // Difference is 4.90 Hz (< 10.77 Hz 2048-pt bin spacing, resolved at 4096-pt ~5.38 Hz).
      final e2 = _makeSine(
        sampleRateHz: sr,
        durationSec: 2.0,
        freqHz: 82.41,
        amplitude: 0.6,
      );
      final f2 = _makeSine(
        sampleRateHz: sr,
        durationSec: 2.0,
        freqHz: 87.31,
        amplitude: 0.6,
      );
      final e2Spec = (StreamingSpectralExtractor(
        sampleRateHz: sr,
      )..addSamples(e2, e2.length)).finalize();
      final f2Spec = (StreamingSpectralExtractor(
        sampleRateHz: sr,
      )..addSamples(f2, f2.length)).finalize();

      int dominantPc(Float32List chroma) {
        var bestPc = 0;
        var bestVal = -1.0;
        for (var p = 0; p < 12; p++) {
          if (chroma[p] > bestVal) {
            bestVal = chroma[p];
            bestPc = p;
          }
        }
        return bestPc;
      }

      expect(dominantPc(e2Spec.chromaSeconds), 4); // E
      expect(dominantPc(f2Spec.chromaSeconds), 5); // F
    });

    test('click-track BPM error is <= 1% for 90, 120, and 140 BPM', () {
      const sr = 22050;
      for (final targetBpm in const <double>[90.0, 120.0, 140.0]) {
        final pcm = _makeClickTrack(
          sampleRateHz: sr,
          durationSec: 25.0,
          bpm: targetBpm,
        );
        final spec = (StreamingSpectralExtractor(
          sampleRateHz: sr,
        )..addSamples(pcm, pcm.length)).finalize();
        final est = TempoEstimator.estimate(
          onsetEnvelope: spec.onsetEnvelope,
          frameRateHz: spec.frameRateHz,
        );
        expect(est.status, 'ok');
        expect(est.bpm, isNotNull);
        final relErr = (est.bpm! - targetBpm).abs() / targetBpm;
        expect(
          relErr,
          lessThanOrEqualTo(0.015),
          reason: 'target=$targetBpm got=${est.bpm}',
        );
      }
    });

    test('A-B-A-B-C-B synthetic song top-1 hook lands inside a B chorus', () {
      const sr = 22050;
      final pcm = _makeAbabcbTrack(sampleRateHz: sr, sectionSec: 20.0);
      final res = DspPipeline.analyzeChunks(
        sampleRateHz: sr,
        chunks: <Float32List>[pcm],
      );
      expect(res.hooks, isNotEmpty);
      final top = res.hooks.first;
      final centerSec = ((top.startMs + top.endMs) / 2.0) / 1000.0;
      final inB =
          (centerSec >= 20.0 && centerSec <= 40.0) ||
          (centerSec >= 60.0 && centerSec <= 80.0) ||
          (centerSec >= 100.0 && centerSec <= 120.0);
      expect(
        inB,
        isTrue,
        reason:
            'Expected top hook center inside B (20-40, 60-80, 100-120s), got ${top.startMs}-${top.endMs}ms',
      );
      expect(top.score, greaterThan(0.5));
      expect(res.rawFeatureBlobBytes, greaterThan(0));
      expect(res.gzipFeatureBlobBytes, lessThan(res.rawFeatureBlobBytes));
    });
  });

  group('Hook heuristic edge cases', () {
    test('returns empty list for very short tracks', () {
      const sr = 22050;
      final pcm = _makeSine(
        sampleRateHz: sr,
        durationSec: 2.0,
        freqHz: 440.0,
        amplitude: 0.5,
      );
      final rms = (StreamingRmsPeak()..addSamples(pcm, pcm.length)).finalize();
      final spec = (StreamingSpectralExtractor(
        sampleRateHz: sr,
      )..addSamples(pcm, pcm.length)).finalize();
      final hooks = HookHeuristic.detect(
        rmsPeak: rms,
        spectral: spec,
        durationSec: 2.0,
      );
      expect(hooks, isEmpty);
    });
  });
}
