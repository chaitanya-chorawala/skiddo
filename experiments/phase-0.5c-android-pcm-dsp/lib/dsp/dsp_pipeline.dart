import 'dart:io';
import 'dart:typed_data';

import 'hook_heuristic.dart';
import 'lufs_meter.dart';
import 'pcm_models.dart';
import 'rms_peak.dart';
import 'spectral_features.dart';
import 'tempo_estimator.dart';

/// Pure-Dart streaming DSP pipeline operating on bounded mono float32 PCM chunks.
///
/// Never loads an entire decoded track into memory. Also measures the serialized
/// intermediate feature payload size (raw vs gzip) to inform ADR-012 storage
/// decisions (`track_features.frames_blob` vs cache file).
class DspPipeline {
  const DspPipeline._();

  /// Analyze a stream/generator of mono float32 PCM chunks.
  static DspAnalysisResult analyzeChunks({
    required int sampleRateHz,
    required Iterable<Float32List> chunks,
    int chunkFrames = 16384,
    bool Function()? isCancelled,
    bool includeSpectral = true,
  }) {
    final totalSw = Stopwatch()..start();
    final lufsMeter = LufsMeter(sampleRateHz: sampleRateHz, channels: 1);
    final rmsMeter = StreamingRmsPeak(windowSize: 2048, hopSize: 512);
    final spectralExtractor = includeSpectral
        ? StreamingSpectralExtractor(
            sampleRateHz: sampleRateHz,
            stftFftSize: 2048,
            stftHopSize: 512,
            chromaFftSize: 4096,
          )
        : null;

    var lufsUs = 0;
    var rmsUs = 0;
    var spectralUs = 0;
    var totalFrames = 0;
    var cancelled = false;

    final sw = Stopwatch();
    for (final chunk in chunks) {
      if (isCancelled != null && isCancelled()) {
        cancelled = true;
        break;
      }
      final count = chunk.length;
      if (count == 0) continue;
      totalFrames += count;

      sw
        ..reset()
        ..start();
      lufsMeter.processInterleaved(chunk, count);
      sw.stop();
      lufsUs += sw.elapsedMicroseconds;

      sw
        ..reset()
        ..start();
      rmsMeter.addSamples(chunk, count);
      sw.stop();
      rmsUs += sw.elapsedMicroseconds;

      if (spectralExtractor != null) {
        sw
          ..reset()
          ..start();
        spectralExtractor.addSamples(chunk, count);
        sw.stop();
        spectralUs += sw.elapsedMicroseconds;
      }
    }

    sw
      ..reset()
      ..start();
    final lufsResult = lufsMeter.finalize();
    sw.stop();
    lufsUs += sw.elapsedMicroseconds;

    sw
      ..reset()
      ..start();
    final rmsResult = rmsMeter.finalize();
    sw.stop();
    rmsUs += sw.elapsedMicroseconds;

    SpectralFeaturesSummary spectralResult;
    if (spectralExtractor != null) {
      sw
        ..reset()
        ..start();
      spectralResult = spectralExtractor.finalize();
      sw.stop();
      spectralUs += sw.elapsedMicroseconds;
    } else {
      spectralResult = SpectralFeaturesSummary(
        onsetEnvelope: Float32List(0),
        onsetTimesSec: const <double>[],
        onsetDensityPerSec: 0.0,
        meanCentroidHz: 0.0,
        meanFlatness: 0.0,
        bassRatio: 0.0,
        midRatio: 0.0,
        highRatio: 0.0,
        frameMidEnergy: Float32List(0),
        chromaSeconds: Float32List(0),
        stftFftSize: 0,
        stftHopSize: 0,
        chromaFftSize: 0,
        chromaHopSize: 0,
        frameRateHz: 0.0,
        chromaRateHz: 0.0,
      );
    }

    final durationSec = sampleRateHz > 0 ? totalFrames / sampleRateHz : 0.0;

    sw
      ..reset()
      ..start();
    final tempoResult = (!cancelled && includeSpectral)
        ? TempoEstimator.estimate(
            onsetEnvelope: spectralResult.onsetEnvelope,
            frameRateHz: spectralResult.frameRateHz,
          )
        : const TempoEstimate(
            bpm: null,
            confidence: 0.0,
            lagPeakRatio: 0.0,
            status: 'skipped',
            note: 'Skipped (cancelled or core-only mode).',
          );
    sw.stop();
    final tempoUs = sw.elapsedMicroseconds;

    sw
      ..reset()
      ..start();
    final hooks = (!cancelled && includeSpectral)
        ? HookHeuristic.detect(
            rmsPeak: rmsResult,
            spectral: spectralResult,
            durationSec: durationSec,
          )
        : const <HookCandidate>[];
    sw.stop();
    final hookUs = sw.elapsedMicroseconds;

    // Estimate compact intermediate feature blob size (frame RMS + onset + mid + chroma + waveform).
    var rawBlobBytes = 0;
    var gzipBlobBytes = 0;
    if (!cancelled) {
      final rawBytes = _packFeatureBlob(rmsResult, spectralResult);
      rawBlobBytes = rawBytes.length;
      gzipBlobBytes = gzip.encode(rawBytes).length;
    }

    totalSw.stop();
    return DspAnalysisResult(
      sampleRateHz: sampleRateHz,
      totalFrames: totalFrames,
      durationSec: durationSec,
      chunkFrames: chunkFrames,
      cancelled: cancelled,
      lufs: lufsResult,
      rmsPeak: rmsResult,
      spectral: spectralResult,
      tempo: tempoResult,
      hooks: hooks,
      rawFeatureBlobBytes: rawBlobBytes,
      gzipFeatureBlobBytes: gzipBlobBytes,
      elapsedLufsMs: lufsUs / 1000.0,
      elapsedRmsMs: rmsUs / 1000.0,
      elapsedSpectralMs: spectralUs / 1000.0,
      elapsedTempoMs: tempoUs / 1000.0,
      elapsedHookMs: hookUs / 1000.0,
      elapsedTotalMs: totalSw.elapsedMicroseconds / 1000.0,
    );
  }

  /// Analyze a mono float32 little-endian raw PCM file using bounded reads.
  static DspAnalysisResult analyzeMonoFloat32File({
    required String path,
    required int sampleRateHz,
    int chunkFrames = 16384,
    bool Function()? isCancelled,
    bool includeSpectral = true,
  }) {
    final safeChunk = chunkFrames.clamp(512, 131072);
    final file = File(path);
    if (!file.existsSync()) {
      throw FileSystemException('PCM file does not exist', path);
    }
    final raf = file.openSync(mode: FileMode.read);
    try {
      Iterable<Float32List> chunkGen() sync* {
        final chunkBytes = safeChunk * 4;
        while (true) {
          final bytes = raf.readSync(chunkBytes);
          if (bytes.isEmpty) break;
          final frames = bytes.length ~/ 4;
          if (frames <= 0) break;
          final bd = ByteData.sublistView(bytes, 0, frames * 4);
          final out = Float32List(frames);
          for (var i = 0; i < frames; i++) {
            final v = bd.getFloat32(i * 4, Endian.little);
            out[i] = v.isFinite ? v : 0.0;
          }
          yield out;
        }
      }

      return analyzeChunks(
        sampleRateHz: sampleRateHz,
        chunks: chunkGen(),
        chunkFrames: safeChunk,
        isCancelled: isCancelled,
        includeSpectral: includeSpectral,
      );
    } finally {
      raf.closeSync();
    }
  }

  /// Core-only streaming LUFS + RMS + peak benchmark on a mono float32 PCM file
  /// (apples-to-apples comparison against Kotlin `NativeLufsMeter`).
  static Map<String, Object?> benchmarkCoreLufsOnMonoFloat32File({
    required String path,
    required int sampleRateHz,
    int chunkFrames = 16384,
  }) {
    final sw = Stopwatch()..start();
    final safeChunk = chunkFrames.clamp(512, 131072);
    final meter = LufsMeter(sampleRateHz: sampleRateHz, channels: 1);
    final raf = File(path).openSync(mode: FileMode.read);
    try {
      final chunkBytes = safeChunk * 4;
      while (true) {
        final bytes = raf.readSync(chunkBytes);
        if (bytes.isEmpty) break;
        final frames = bytes.length ~/ 4;
        if (frames <= 0) break;
        final bd = ByteData.sublistView(bytes, 0, frames * 4);
        final out = Float32List(frames);
        for (var i = 0; i < frames; i++) {
          final v = bd.getFloat32(i * 4, Endian.little);
          out[i] = v.isFinite ? v : 0.0;
        }
        meter.processInterleaved(out, frames);
      }
    } finally {
      raf.closeSync();
    }
    final res = meter.finalize();
    sw.stop();
    return {
      'ok': true,
      'elapsedMs': sw.elapsedMicroseconds / 1000.0,
      'dsp': res.toJson(),
    };
  }

  static Uint8List _packFeatureBlob(
    RmsPeakSummary rms,
    SpectralFeaturesSummary spec,
  ) {
    final totalBytes =
        rms.frameRms.length * 4 +
        rms.waveformPeaks.length * 4 +
        spec.onsetEnvelope.length * 4 +
        spec.frameMidEnergy.length * 4 +
        spec.chromaSeconds.length * 4;
    final builder = BytesBuilder(copy: false);
    void appendF32(Float32List arr) {
      if (arr.isEmpty) return;
      builder.add(arr.buffer.asUint8List(arr.offsetInBytes, arr.lengthInBytes));
    }

    appendF32(rms.frameRms);
    appendF32(rms.waveformPeaks);
    appendF32(spec.onsetEnvelope);
    appendF32(spec.frameMidEnergy);
    appendF32(spec.chromaSeconds);
    final out = builder.takeBytes();
    assert(out.length == totalBytes);
    return out;
  }
}
