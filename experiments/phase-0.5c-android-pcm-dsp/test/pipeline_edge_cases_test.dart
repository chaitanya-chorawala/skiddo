import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/dsp_pipeline.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/lufs_meter.dart';
import 'package:skiddo_pcm_dsp_poc/dsp/tempo_estimator.dart';

Iterable<Float32List> _sliceIntoChunks(Float32List data, int chunkSize) sync* {
  var offset = 0;
  while (offset < data.length) {
    final end = math.min(data.length, offset + chunkSize);
    yield Float32List.fromList(data.sublist(offset, end));
    offset = end;
  }
}

void main() {
  group('Chunk boundary invariance', () {
    test(
      'produces identical LUFS, RMS, peak, and feature sizes across chunk sizes',
      () {
        const sr = 22050;
        final total = sr * 6;
        final full = Float32List(total);
        for (var i = 0; i < total; i++) {
          full[i] =
              0.35 * math.sin(2.0 * math.pi * 440.0 * i / sr) +
              0.15 * math.sin(2.0 * math.pi * 110.0 * i / sr);
        }

        final r1 = DspPipeline.analyzeChunks(
          sampleRateHz: sr,
          chunks: _sliceIntoChunks(
            full,
            1009,
          ), // intentionally non-power-of-two
          chunkFrames: 1009,
        );
        final r2 = DspPipeline.analyzeChunks(
          sampleRateHz: sr,
          chunks: _sliceIntoChunks(full, 4096),
          chunkFrames: 4096,
        );
        final r3 = DspPipeline.analyzeChunks(
          sampleRateHz: sr,
          chunks: _sliceIntoChunks(full, 16384),
          chunkFrames: 16384,
        );

        expect(r1.totalFrames, total);
        expect(r2.totalFrames, total);
        expect(r3.totalFrames, total);

        expect(r1.lufs.lufs!, closeTo(r2.lufs.lufs!, 1e-6));
        expect(r1.lufs.lufs!, closeTo(r3.lufs.lufs!, 1e-6));
        expect(r1.rmsPeak.meanRms, closeTo(r2.rmsPeak.meanRms, 1e-6));
        expect(r1.rmsPeak.samplePeak, closeTo(r3.rmsPeak.samplePeak, 1e-6));
        expect(r1.rawFeatureBlobBytes, r2.rawFeatureBlobBytes);
        expect(r1.rawFeatureBlobBytes, r3.rawFeatureBlobBytes);
      },
    );

    test(
      'preserves stereo LUFS across odd chunk sizes splitting L/R frames',
      () {
        const sr = 48000;
        const frames = sr * 2;
        final amp = math.pow(10.0, -20.0 / 20.0).toDouble();
        final stereo = Float32List(frames * 2);
        for (var i = 0; i < frames; i++) {
          final s = amp * math.sin(2.0 * math.pi * 1000.0 * i / sr);
          stereo[i * 2] = s;
          stereo[i * 2 + 1] = -s; // anti-phase stereo
        }

        final whole = DspPipeline.analyzeChunks(
          sampleRateHz: sr,
          channels: 2,
          chunks: <Float32List>[stereo],
          includeSpectral: false,
        );
        final splitOdd = DspPipeline.analyzeChunks(
          sampleRateHz: sr,
          channels: 2,
          chunks: _sliceIntoChunks(
            stereo,
            1009,
          ), // odd sample count splits L/R!
          chunkFrames: 504,
          includeSpectral: false,
        );

        expect(splitOdd.totalFrames, frames);
        expect(splitOdd.lufs.status, 'ok');
        expect(splitOdd.lufs.lufs!, closeTo(whole.lufs.lufs!, 1e-6));
        expect(splitOdd.lufs.lufs!, closeTo(-20.00, 0.15));
      },
    );
  });

  group('Numerical & duration edge cases', () {
    test('pure silence reports gated_silence and zero peak', () {
      const sr = 44100;
      final silence = Float32List(sr * 2);
      final res = DspPipeline.analyzeChunks(
        sampleRateHz: sr,
        chunks: <Float32List>[silence],
      );
      expect(res.lufs.status, 'gated_silence');
      expect(res.lufs.lufs, isNull);
      expect(res.rmsPeak.samplePeak, 0.0);
      expect(res.tempo.status, 'insufficient_duration');
      expect(res.hooks, isEmpty);
    });

    test('duration < 400 ms reports insufficient_duration for BS.1770', () {
      const sr = 48000;
      final shortBuf = Float32List((sr * 0.25).round());
      for (var i = 0; i < shortBuf.length; i++) {
        shortBuf[i] = 0.5 * math.sin(2.0 * math.pi * 1000.0 * i / sr);
      }
      final meter = LufsMeter(sampleRateHz: sr, channels: 1)
        ..processInterleaved(shortBuf, shortBuf.length);
      final res = meter.finalize();
      expect(res.status, 'insufficient_duration');
      expect(res.lufs, isNull);
      expect(res.samplePeak, greaterThan(0.49));
    });

    test('NaN and Infinity samples are sanitized safely', () {
      const sr = 22050;
      final dirty = Float32List(sr * 2);
      for (var i = 0; i < dirty.length; i++) {
        dirty[i] = 0.3 * math.sin(2.0 * math.pi * 500.0 * i / sr);
      }
      dirty[100] = double.nan;
      dirty[200] = double.infinity;
      dirty[300] = double.negativeInfinity;

      final res = DspPipeline.analyzeChunks(
        sampleRateHz: sr,
        chunks: <Float32List>[dirty],
      );
      expect(res.lufs.status, 'ok');
      expect(res.lufs.lufs!.isFinite, isTrue);
      expect(res.rmsPeak.meanRms.isFinite, isTrue);
      expect(res.rmsPeak.samplePeak.isFinite, isTrue);
    });

    test('empty onset envelope returns low_onset_activity', () {
      final est = TempoEstimator.estimate(
        onsetEnvelope: Float32List(500),
        frameRateHz: 43.0,
      );
      expect(est.status, 'low_onset_activity');
      expect(est.bpm, isNull);
    });
  });

  group('Cancellation and malformed file inputs', () {
    test('analyzeChunks stops immediately when cancelled', () {
      const sr = 22050;
      final full = Float32List(sr * 10);
      var yielded = 0;
      final res = DspPipeline.analyzeChunks(
        sampleRateHz: sr,
        chunks: _sliceIntoChunks(full, 4096),
        isCancelled: () {
          yielded++;
          return yielded > 2;
        },
      );
      expect(res.cancelled, isTrue);
      expect(res.totalFrames, lessThan(full.length));
      expect(res.totalFrames, 8192);
    });

    test(
      'analyzeMonoFloat32File throws on missing file and handles zero-byte file',
      () {
        final tmpDir = Directory.systemTemp.createTempSync('skiddo_05c_test_');
        try {
          expect(
            () => DspPipeline.analyzeMonoFloat32File(
              path: '${tmpDir.path}/does_not_exist.pcm',
              sampleRateHz: 22050,
            ),
            throwsA(isA<FileSystemException>()),
          );

          final emptyFile = File('${tmpDir.path}/empty.pcm')
            ..writeAsBytesSync(const []);
          final emptyRes = DspPipeline.analyzeMonoFloat32File(
            path: emptyFile.path,
            sampleRateHz: 22050,
          );
          expect(emptyRes.totalFrames, 0);
          expect(emptyRes.lufs.status, 'insufficient_duration');
          expect(emptyRes.cancelled, isFalse);

          // Truncated non-multiple-of-4 bytes (3 bytes) must not crash.
          final truncFile = File('${tmpDir.path}/trunc.pcm')
            ..writeAsBytesSync(const [1, 2, 3]);
          final truncRes = DspPipeline.analyzeMonoFloat32File(
            path: truncFile.path,
            sampleRateHz: 22050,
          );
          expect(truncRes.totalFrames, 0);
          expect(truncRes.cancelled, isFalse);
        } finally {
          tmpDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
