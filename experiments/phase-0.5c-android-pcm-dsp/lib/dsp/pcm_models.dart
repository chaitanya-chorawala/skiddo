import 'dart:typed_data';

/// Result of ITU-R BS.1770-4 compatible K-weighting + dual-stage gating meter.
///
/// NOTE: Reports sample peak (`max(|x|)`), NOT oversampled true peak.
class LufsMeasurement {
  const LufsMeasurement({
    required this.lufs,
    required this.status,
    required this.gatingBlockCount,
    required this.totalFrames,
    required this.samplePeak,
    required this.samplePeakDb,
    required this.rms,
    required this.rmsDb,
  });

  final double? lufs;

  /// One of: `ok`, `insufficient_duration`, `gated_silence`.
  final String status;
  final int gatingBlockCount;
  final int totalFrames;
  final double samplePeak;
  final double samplePeakDb;
  final double rms;
  final double rmsDb;

  Map<String, Object?> toJson() => {
    'lufs': lufs,
    'lufsStatus': status,
    'gatingBlockCount': gatingBlockCount,
    'totalFrames': totalFrames,
    'samplePeak': samplePeak,
    'samplePeakDb': samplePeakDb,
    'rms': rms,
    'rmsDb': rmsDb,
    'note': 'sample_peak_not_true_peak',
  };
}

/// Windowed RMS / short-time energy and compact waveform peak summary.
class RmsPeakSummary {
  const RmsPeakSummary({
    required this.frameRms,
    required this.frameDbfs,
    required this.meanRms,
    required this.meanDbfs,
    required this.stdRms,
    required this.samplePeak,
    required this.samplePeakDb,
    required this.crestFactorDb,
    required this.waveformPeaks,
    required this.windowSize,
    required this.hopSize,
  });

  final Float32List frameRms;
  final Float32List frameDbfs;
  final double meanRms;
  final double meanDbfs;
  final double stdRms;
  final double samplePeak;
  final double samplePeakDb;
  final double crestFactorDb;
  final Float32List waveformPeaks;
  final int windowSize;
  final int hopSize;

  Map<String, Object?> toJson() => {
    'frameCount': frameRms.length,
    'windowSize': windowSize,
    'hopSize': hopSize,
    'meanRms': meanRms,
    'meanDbfs': meanDbfs,
    'stdRms': stdRms,
    'samplePeak': samplePeak,
    'samplePeakDb': samplePeakDb,
    'crestFactorDb': crestFactorDb,
    'waveformBucketCount': waveformPeaks.length,
  };
}

/// STFT spectral, onset, and long-window (4096-pt) bass-capable chroma features.
class SpectralFeaturesSummary {
  const SpectralFeaturesSummary({
    required this.onsetEnvelope,
    required this.onsetTimesSec,
    required this.onsetDensityPerSec,
    required this.meanCentroidHz,
    required this.meanFlatness,
    required this.bassRatio,
    required this.midRatio,
    required this.highRatio,
    required this.frameMidEnergy,
    required this.chromaSeconds,
    required this.stftFftSize,
    required this.stftHopSize,
    required this.chromaFftSize,
    required this.chromaHopSize,
    required this.frameRateHz,
    required this.chromaRateHz,
  });

  final Float32List onsetEnvelope;
  final List<double> onsetTimesSec;
  final double onsetDensityPerSec;
  final double meanCentroidHz;
  final double meanFlatness;
  final double bassRatio;
  final double midRatio;
  final double highRatio;
  final Float32List frameMidEnergy;

  /// Flattened row-major array of 12-bin L2-normalized chroma vectors (1 Hz).
  final Float32List chromaSeconds;
  final int stftFftSize;
  final int stftHopSize;
  final int chromaFftSize;
  final int chromaHopSize;
  final double frameRateHz;
  final double chromaRateHz;

  int get chromaSecondCount => chromaSeconds.length ~/ 12;

  Map<String, Object?> toJson() => {
    'onsetFrameCount': onsetEnvelope.length,
    'onsetCount': onsetTimesSec.length,
    'onsetDensityPerSec': onsetDensityPerSec,
    'meanCentroidHz': meanCentroidHz,
    'meanFlatness': meanFlatness,
    'bassRatio': bassRatio,
    'midRatio': midRatio,
    'highRatio': highRatio,
    'stftFftSize': stftFftSize,
    'stftHopSize': stftHopSize,
    'chromaFftSize': chromaFftSize,
    'chromaHopSize': chromaHopSize,
    'chromaBinSpacingHz': chromaFftSize > 0
        ? frameRateHz * stftHopSize / chromaFftSize
        : 0.0,
    'chromaSecondCount': chromaSecondCount,
  };
}

/// Exploratory autocorrelation tempogram tempo estimate.
class TempoEstimate {
  const TempoEstimate({
    required this.bpm,
    required this.confidence,
    required this.lagPeakRatio,
    required this.status,
    required this.note,
  });

  final double? bpm;
  final double confidence;
  final double lagPeakRatio;

  /// One of: `ok`, `insufficient_duration`, `low_onset_activity`.
  final String status;
  final String note;

  Map<String, Object?> toJson() => {
    'bpm': bpm,
    'confidence': confidence,
    'lagPeakRatio': lagPeakRatio,
    'status': status,
    'note': note,
  };
}

/// Candidate high-energy / hook region returned by the heuristic scorer.
class HookCandidate {
  const HookCandidate({
    required this.startMs,
    required this.endMs,
    required this.score,
    required this.confidence,
    required this.energyScore,
    required this.repetitionScore,
    required this.onsetScore,
    required this.midScore,
    required this.boundaryScore,
    required this.reasonTags,
  });

  final int startMs;
  final int endMs;
  final double score;
  final double confidence;
  final double energyScore;
  final double repetitionScore;
  final double onsetScore;
  final double midScore;
  final double boundaryScore;
  final List<String> reasonTags;

  Map<String, Object?> toJson() => {
    'startMs': startMs,
    'endMs': endMs,
    'score': score,
    'confidence': confidence,
    'energyScore': energyScore,
    'repetitionScore': repetitionScore,
    'onsetScore': onsetScore,
    'midScore': midScore,
    'boundaryScore': boundaryScore,
    'reasonTags': reasonTags,
  };
}

/// Full pure-Dart DSP analysis result with timing and feature blob sizes.
class DspAnalysisResult {
  const DspAnalysisResult({
    required this.sampleRateHz,
    required this.totalFrames,
    required this.durationSec,
    required this.chunkFrames,
    required this.cancelled,
    required this.lufs,
    required this.rmsPeak,
    required this.spectral,
    required this.tempo,
    required this.hooks,
    required this.rawFeatureBlobBytes,
    required this.gzipFeatureBlobBytes,
    required this.elapsedLufsMs,
    required this.elapsedRmsMs,
    required this.elapsedSpectralMs,
    required this.elapsedTempoMs,
    required this.elapsedHookMs,
    required this.elapsedTotalMs,
    this.error,
  });

  final int sampleRateHz;
  final int totalFrames;
  final double durationSec;
  final int chunkFrames;
  final bool cancelled;
  final LufsMeasurement lufs;
  final RmsPeakSummary rmsPeak;
  final SpectralFeaturesSummary spectral;
  final TempoEstimate tempo;
  final List<HookCandidate> hooks;
  final int rawFeatureBlobBytes;
  final int gzipFeatureBlobBytes;
  final double elapsedLufsMs;
  final double elapsedRmsMs;
  final double elapsedSpectralMs;
  final double elapsedTempoMs;
  final double elapsedHookMs;
  final double elapsedTotalMs;
  final String? error;

  Map<String, Object?> toJson() => {
    'sampleRateHz': sampleRateHz,
    'totalFrames': totalFrames,
    'durationSec': durationSec,
    'chunkFrames': chunkFrames,
    'cancelled': cancelled,
    'error': error,
    'lufs': lufs.toJson(),
    'rmsPeak': rmsPeak.toJson(),
    'spectral': spectral.toJson(),
    'tempo': tempo.toJson(),
    'hooks': hooks.map((h) => h.toJson()).toList(),
    'featureBlob': {
      'rawBytes': rawFeatureBlobBytes,
      'gzipBytes': gzipFeatureBlobBytes,
    },
    'timingsMs': {
      'lufs': elapsedLufsMs,
      'rmsPeak': elapsedRmsMs,
      'spectralAndChroma': elapsedSpectralMs,
      'tempo': elapsedTempoMs,
      'hookHeuristic': elapsedHookMs,
      'total': elapsedTotalMs,
    },
  };
}
