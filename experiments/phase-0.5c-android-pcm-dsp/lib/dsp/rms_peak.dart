import 'dart:math' as math;
import 'dart:typed_data';

import 'pcm_models.dart';

/// Streaming windowed RMS / short-time energy, sample peak, and compact
/// waveform peak accumulator.
///
/// NOTE: Reports RMS energy and sample peak (`max(|x|)`). Do NOT confuse RMS
/// with ITU-R BS.1770 integrated loudness or sample peak with true peak.
class StreamingRmsPeak {
  StreamingRmsPeak({
    this.windowSize = 2048,
    this.hopSize = 512,
    this.waveformBuckets = 240,
  }) : assert(windowSize > 0),
       assert(hopSize > 0),
       assert(waveformBuckets > 0),
       _ring = Float64List(windowSize);

  final int windowSize;
  final int hopSize;
  final int waveformBuckets;

  final Float64List _ring;
  int _ringFilled = 0;
  int _ringCursor = 0;
  int _hopAccum = 0;
  double _rollingSumSq = 0.0;

  final List<double> _frameRmsList = <double>[];
  double _samplePeak = 0.0;
  int _totalSamples = 0;

  void addSamples(Float32List samples, int count) {
    final w = windowSize;
    final h = hopSize;
    for (var i = 0; i < count; i++) {
      final raw = samples[i];
      final x = raw.isFinite ? raw : 0.0;
      final ax = x.abs();
      if (ax > _samplePeak) _samplePeak = ax;
      _totalSamples++;

      final sq = x * x;
      if (_ringFilled < w) {
        _ring[_ringCursor] = sq;
        _rollingSumSq += sq;
        _ringCursor = (_ringCursor + 1) % w;
        _ringFilled++;
        if (_ringFilled == w) {
          _emitFrame();
          _hopAccum = 0;
        }
      } else {
        final oldest = _ring[_ringCursor];
        _ring[_ringCursor] = sq;
        _rollingSumSq += sq - oldest;
        if (_rollingSumSq < 0.0) _rollingSumSq = 0.0;
        _ringCursor = (_ringCursor + 1) % w;
        _hopAccum++;
        if (_hopAccum >= h) {
          _emitFrame();
          _hopAccum = 0;
        }
      }
    }
  }

  void _emitFrame() {
    final rms = math.sqrt(_rollingSumSq / windowSize);
    _frameRmsList.add(rms);
  }

  RmsPeakSummary finalize() {
    // Handle short signals (< windowSize) gracefully with one partial-frame RMS.
    if (_frameRmsList.isEmpty && _totalSamples > 0) {
      final rms = math.sqrt(_rollingSumSq / _ringFilled);
      _frameRmsList.add(rms);
    }

    final n = _frameRmsList.length;
    final frameRms = Float32List(n);
    final frameDbfs = Float32List(n);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final r = _frameRmsList[i];
      frameRms[i] = r;
      frameDbfs[i] = r > 1e-12 ? 20.0 * _log10(r) : -120.0;
      sum += r;
    }
    final meanRms = n > 0 ? sum / n : 0.0;
    var varSum = 0.0;
    for (var i = 0; i < n; i++) {
      final d = frameRms[i] - meanRms;
      varSum += d * d;
    }
    final stdRms = n > 0 ? math.sqrt(varSum / n) : 0.0;
    final meanDbfs = meanRms > 1e-12 ? 20.0 * _log10(meanRms) : -120.0;
    final peakDb = _samplePeak > 1e-12 ? 20.0 * _log10(_samplePeak) : -120.0;
    final crestFactorDb = (_samplePeak > 1e-12 && meanRms > 1e-12)
        ? 20.0 * _log10(_samplePeak / meanRms)
        : 0.0;

    final peaks = Float32List(waveformBuckets);
    if (n > 0) {
      final maxRms = frameRms.fold<double>(0.0, (a, b) => b > a ? b : a);
      final norm = maxRms > 1e-12 ? 1.0 / maxRms : 0.0;
      for (var b = 0; b < waveformBuckets; b++) {
        final start = (b * n) ~/ waveformBuckets;
        final end = math.max(start + 1, ((b + 1) * n) ~/ waveformBuckets);
        var bucketMax = 0.0;
        for (var i = start; i < end && i < n; i++) {
          if (frameRms[i] > bucketMax) bucketMax = frameRms[i];
        }
        peaks[b] = bucketMax * norm;
      }
    }

    return RmsPeakSummary(
      frameRms: frameRms,
      frameDbfs: frameDbfs,
      meanRms: meanRms,
      meanDbfs: meanDbfs,
      stdRms: stdRms,
      samplePeak: _samplePeak,
      samplePeakDb: peakDb,
      crestFactorDb: crestFactorDb,
      waveformPeaks: peaks,
      windowSize: windowSize,
      hopSize: hopSize,
    );
  }

  static double _log10(double x) => math.log(x) / math.ln10;
}
