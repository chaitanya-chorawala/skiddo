import 'dart:io';
import 'dart:typed_data';

import 'hook_heuristic.dart';
import 'lufs_meter.dart';
import 'pcm_models.dart';
import 'rms_peak.dart';
import 'spectral_features.dart';
import 'tempo_estimator.dart';

/// Pure-Dart streaming DSP pipeline operating on bounded float32 PCM chunks.
///
/// Preserves independent per-channel contributions for ITU-R BS.1770-4
/// integrated loudness (never averages stereo to mono before K-weighting and
/// gating). Downmixes to mono strictly for mono-only RMS/STFT/chroma features.
///
/// Never loads an entire decoded track into memory. Also measures the serialized
/// intermediate feature payload size (raw vs gzip) to inform ADR-012 storage
/// decisions (`track_features.frames_blob` vs cache file).
class DspPipeline {
  const DspPipeline._();

  /// Analyze a stream/generator of interleaved float32 PCM chunks.
  ///
  /// When [channels] > 1, [LufsMeter] processes each channel independently in
  /// interleaved order per ITU-R BS.1770-4 while mono RMS/STFT/chroma receive
  /// an inline channel average. Arbitrary chunk boundaries (even splitting an
  /// interleaved frame) are handled safely via a bounded carryover buffer.
  static DspAnalysisResult analyzeChunks({
    required int sampleRateHz,
    required Iterable<Float32List> chunks,
    int channels = 1,
    int chunkFrames = 16384,
    bool Function()? isCancelled,
    bool includeSpectral = true,
  }) {
    assert(channels > 0);
    final safeChannels = channels < 1 ? 1 : channels;
    final totalSw = Stopwatch()..start();
    final lufsMeter = LufsMeter(
      sampleRateHz: sampleRateHz,
      channels: safeChannels,
    );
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
    Float32List monoScratch = Float32List(0);
    var carryover = Float32List(0);

    final sw = Stopwatch();
    for (final chunk in chunks) {
      if (isCancelled != null && isCancelled()) {
        cancelled = true;
        break;
      }
      if (chunk.isEmpty) continue;

      Float32List interleaved;
      if (safeChannels == 1) {
        interleaved = chunk;
      } else if (carryover.isEmpty) {
        interleaved = chunk;
      } else {
        interleaved = Float32List(carryover.length + chunk.length)
          ..setRange(0, carryover.length, carryover)
          ..setRange(carryover.length, carryover.length + chunk.length, chunk);
        carryover = Float32List(0);
      }

      final frameCount = interleaved.length ~/ safeChannels;
      if (safeChannels > 1) {
        final remainder = interleaved.length - frameCount * safeChannels;
        if (remainder > 0) {
          carryover = Float32List.fromList(
            interleaved.sublist(frameCount * safeChannels),
          );
        }
      }
      if (frameCount == 0) continue;
      totalFrames += frameCount;

      sw
        ..reset()
        ..start();
      lufsMeter.processInterleaved(interleaved, frameCount);
      sw.stop();
      lufsUs += sw.elapsedMicroseconds;

      Float32List monoSamples;
      if (safeChannels == 1) {
        monoSamples = interleaved;
      } else {
        if (monoScratch.length < frameCount) {
          monoScratch = Float32List(frameCount);
        }
        final invCh = 1.0 / safeChannels;
        for (var f = 0; f < frameCount; f++) {
          final base = f * safeChannels;
          var sum = 0.0;
          for (var ch = 0; ch < safeChannels; ch++) {
            final raw = interleaved[base + ch];
            sum += raw.isFinite ? raw : 0.0;
          }
          monoScratch[f] = sum * invCh;
        }
        monoSamples = monoScratch;
      }

      sw
        ..reset()
        ..start();
      rmsMeter.addSamples(monoSamples, frameCount);
      sw.stop();
      rmsUs += sw.elapsedMicroseconds;

      if (spectralExtractor != null) {
        sw
          ..reset()
          ..start();
        spectralExtractor.addSamples(monoSamples, frameCount);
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

  /// Analyze an interleaved float32 little-endian raw PCM file using bounded reads.
  static DspAnalysisResult analyzePcmFloat32File({
    required String path,
    required int sampleRateHz,
    int channels = 1,
    int chunkFrames = 16384,
    bool Function()? isCancelled,
    bool includeSpectral = true,
  }) {
    final safeChannels = channels < 1 ? 1 : channels;
    final safeChunk = chunkFrames.clamp(512, 131072);
    final file = File(path);
    if (!file.existsSync()) {
      throw FileSystemException('PCM file does not exist', path);
    }
    final raf = file.openSync(mode: FileMode.read);
    try {
      Iterable<Float32List> chunkGen() sync* {
        final frameBytes = safeChannels * 4;
        final chunkBytes = safeChunk * frameBytes;
        while (true) {
          final bytes = raf.readSync(chunkBytes);
          if (bytes.isEmpty) break;
          final frames = bytes.length ~/ frameBytes;
          if (frames <= 0) break;
          final samples = frames * safeChannels;
          final bd = ByteData.sublistView(bytes, 0, samples * 4);
          final out = Float32List(samples);
          for (var i = 0; i < samples; i++) {
            final v = bd.getFloat32(i * 4, Endian.little);
            out[i] = v.isFinite ? v : 0.0;
          }
          yield out;
        }
      }

      return analyzeChunks(
        sampleRateHz: sampleRateHz,
        chunks: chunkGen(),
        channels: safeChannels,
        chunkFrames: safeChunk,
        isCancelled: isCancelled,
        includeSpectral: includeSpectral,
      );
    } finally {
      raf.closeSync();
    }
  }

  /// Analyze a mono float32 little-endian raw PCM file using bounded reads.
  static DspAnalysisResult analyzeMonoFloat32File({
    required String path,
    required int sampleRateHz,
    int chunkFrames = 16384,
    bool Function()? isCancelled,
    bool includeSpectral = true,
  }) => analyzePcmFloat32File(
    path: path,
    sampleRateHz: sampleRateHz,
    channels: 1,
    chunkFrames: chunkFrames,
    isCancelled: isCancelled,
    includeSpectral: includeSpectral,
  );

  /// Core-only streaming LUFS + RMS + peak benchmark on an interleaved float32 PCM file
  /// (apples-to-apples comparison against Kotlin `NativeLufsMeter`).
  static Map<String, Object?> benchmarkCoreLufsOnFloat32File({
    required String path,
    required int sampleRateHz,
    int channels = 1,
    int chunkFrames = 16384,
  }) {
    final sw = Stopwatch()..start();
    final safeChannels = channels < 1 ? 1 : channels;
    final safeChunk = chunkFrames.clamp(512, 131072);
    final meter = LufsMeter(sampleRateHz: sampleRateHz, channels: safeChannels);
    final raf = File(path).openSync(mode: FileMode.read);
    try {
      final frameBytes = safeChannels * 4;
      final chunkBytes = safeChunk * frameBytes;
      while (true) {
        final bytes = raf.readSync(chunkBytes);
        if (bytes.isEmpty) break;
        final frames = bytes.length ~/ frameBytes;
        if (frames <= 0) break;
        final samples = frames * safeChannels;
        final bd = ByteData.sublistView(bytes, 0, samples * 4);
        final out = Float32List(samples);
        for (var i = 0; i < samples; i++) {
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

  /// Backwards-compatible wrapper for mono float32 PCM files.
  static Map<String, Object?> benchmarkCoreLufsOnMonoFloat32File({
    required String path,
    required int sampleRateHz,
    int chunkFrames = 16384,
  }) => benchmarkCoreLufsOnFloat32File(
    path: path,
    sampleRateHz: sampleRateHz,
    channels: 1,
    chunkFrames: chunkFrames,
  );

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
