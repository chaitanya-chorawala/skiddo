import 'dart:math' as math;
import 'dart:typed_data';

import 'pcm_models.dart';

class _BiquadCoeffs {
  const _BiquadCoeffs(this.b0, this.b1, this.b2, this.a1, this.a2);
  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;
}

/// Streaming ITU-R BS.1770-4 compatible K-weighting + dual-stage gating meter.
///
/// Analytical bilinear-transform design works for any positive sample rate
/// (verified at 48 kHz against BS.1770-4 Table 1/2). Retains only one scalar
/// mean-square power per 100 ms gating hop (bounded memory).
///
/// IMPORTANT: Measures sample peak (`max(|x|)`), NOT oversampled true peak.
class LufsMeter {
  LufsMeter({required this.sampleRateHz, this.channels = 1})
    : assert(sampleRateHz > 0),
      assert(channels > 0),
      _blockFrames = math.max(1, (sampleRateHz * 0.400).floor()),
      _subBlockFrames = math.max(
        1,
        (math.max(1, (sampleRateHz * 0.400).floor()) ~/ 4),
      ),
      _stage1 = _computePreFilter(sampleRateHz.toDouble()),
      _stage2 = _computeRlbFilter(sampleRateHz.toDouble()),
      _s1z1 = Float64List(channels),
      _s1z2 = Float64List(channels),
      _s2z1 = Float64List(channels),
      _s2z2 = Float64List(channels),
      _channelWeights = Float64List(channels) {
    for (var ch = 0; ch < channels; ch++) {
      if (channels == 6 && ch == 3) {
        _channelWeights[ch] = 0.0; // LFE ignored per BS.1770
      } else if (channels >= 5 && (ch == 4 || ch == 5)) {
        _channelWeights[ch] = 1.41; // surround channels
      } else {
        _channelWeights[ch] = 1.0;
      }
    }
  }

  final int sampleRateHz;
  final int channels;
  final int _blockFrames;
  final int _subBlockFrames;
  final _BiquadCoeffs _stage1;
  final _BiquadCoeffs _stage2;
  final Float64List _s1z1;
  final Float64List _s1z2;
  final Float64List _s2z1;
  final Float64List _s2z2;
  final Float64List _channelWeights;

  final Float64List _subBlockPowers = Float64List(4);
  int _subBlockCursor = 0;
  int _subBlockFilled = 0;
  double _curSubBlockSum = 0.0;
  int _curSubBlockCount = 0;

  final List<double> _blockPowers = <double>[];

  int _totalFrames = 0;
  double _samplePeak = 0.0;
  double _monoSumSq = 0.0;

  /// Process interleaved float32 samples (`length >= frameCount * channels`).
  void processInterleaved(Float32List interleaved, int frameCount) {
    if (frameCount <= 0) return;
    final chCount = channels;
    final invCh = 1.0 / chCount;
    final s1 = _stage1;
    final s2 = _stage2;

    for (var f = 0; f < frameCount; f++) {
      final base = f * chCount;
      var monoSample = 0.0;
      var frameWeightedSq = 0.0;
      for (var ch = 0; ch < chCount; ch++) {
        final raw = interleaved[base + ch];
        final x = raw.isFinite ? raw : 0.0;
        final ax = x.abs();
        if (ax > _samplePeak) _samplePeak = ax;
        monoSample += x;

        final w = _channelWeights[ch];
        if (w > 0.0) {
          final y1 = s1.b0 * x + _s1z1[ch];
          _s1z1[ch] = s1.b1 * x - s1.a1 * y1 + _s1z2[ch];
          _s1z2[ch] = s1.b2 * x - s1.a2 * y1;

          final y2 = s2.b0 * y1 + _s2z1[ch];
          _s2z1[ch] = s2.b1 * y1 - s2.a1 * y2 + _s2z2[ch];
          _s2z2[ch] = s2.b2 * y1 - s2.a2 * y2;

          frameWeightedSq += w * y2 * y2;
        }
      }

      final mono = monoSample * invCh;
      _monoSumSq += mono * mono;
      _curSubBlockSum += frameWeightedSq;
      _curSubBlockCount++;
      _totalFrames++;

      if (_curSubBlockCount >= _subBlockFrames) {
        _subBlockPowers[_subBlockCursor] = _curSubBlockSum / _curSubBlockCount;
        _subBlockCursor = (_subBlockCursor + 1) & 3;
        if (_subBlockFilled < 4) _subBlockFilled++;
        if (_subBlockFilled == 4) {
          final blockMean =
              (_subBlockPowers[0] +
                  _subBlockPowers[1] +
                  _subBlockPowers[2] +
                  _subBlockPowers[3]) *
              0.25;
          _blockPowers.add(blockMean);
        }
        _curSubBlockSum = 0.0;
        _curSubBlockCount = 0;
      }
    }
  }

  LufsMeasurement finalize() {
    final rms = _totalFrames > 0 ? math.sqrt(_monoSumSq / _totalFrames) : 0.0;
    final rmsDb = rms > 1e-12 ? 20.0 * _log10(rms) : -120.0;
    final peakDb = _samplePeak > 1e-12 ? 20.0 * _log10(_samplePeak) : -120.0;

    if (_totalFrames < _blockFrames || _blockPowers.isEmpty) {
      return LufsMeasurement(
        lufs: null,
        status: 'insufficient_duration',
        gatingBlockCount: _blockPowers.length,
        totalFrames: _totalFrames,
        samplePeak: _samplePeak,
        samplePeakDb: peakDb,
        rms: rms,
        rmsDb: rmsDb,
      );
    }

    final absThreshPower = math.pow(10.0, (-70.0 + 0.691) / 10.0).toDouble();
    var absSum = 0.0;
    var absCount = 0;
    for (final p in _blockPowers) {
      if (p > absThreshPower) {
        absSum += p;
        absCount++;
      }
    }
    if (absCount == 0) {
      return LufsMeasurement(
        lufs: null,
        status: 'gated_silence',
        gatingBlockCount: _blockPowers.length,
        totalFrames: _totalFrames,
        samplePeak: _samplePeak,
        samplePeakDb: peakDb,
        rms: rms,
        rmsDb: rmsDb,
      );
    }

    final ungatedLufs = -0.691 + 10.0 * _log10(absSum / absCount);
    final relThreshLufs = ungatedLufs - 10.0;
    final relThreshPower = math
        .pow(10.0, (relThreshLufs + 0.691) / 10.0)
        .toDouble();

    var relSum = 0.0;
    var relCount = 0;
    for (final p in _blockPowers) {
      if (p > absThreshPower && p > relThreshPower) {
        relSum += p;
        relCount++;
      }
    }
    if (relCount == 0) {
      return LufsMeasurement(
        lufs: null,
        status: 'gated_silence',
        gatingBlockCount: _blockPowers.length,
        totalFrames: _totalFrames,
        samplePeak: _samplePeak,
        samplePeakDb: peakDb,
        rms: rms,
        rmsDb: rmsDb,
      );
    }

    final lufs = -0.691 + 10.0 * _log10(relSum / relCount);
    return LufsMeasurement(
      lufs: lufs,
      status: 'ok',
      gatingBlockCount: _blockPowers.length,
      totalFrames: _totalFrames,
      samplePeak: _samplePeak,
      samplePeakDb: peakDb,
      rms: rms,
      rmsDb: rmsDb,
    );
  }

  static double _log10(double x) => math.log(x) / math.ln10;

  static _BiquadCoeffs _computePreFilter(double fs) {
    const db = 3.999843853973347;
    const f0 = 1681.974450955533;
    const q = 0.7071752369554196;
    final k = math.tan(math.pi * f0 / fs);
    final vh = math.pow(10.0, db / 20.0).toDouble();
    final vb = math.pow(vh, 0.4996667741545416).toDouble();
    final a0 = 1.0 + k / q + k * k;
    return _BiquadCoeffs(
      (vh + vb * k / q + k * k) / a0,
      2.0 * (k * k - vh) / a0,
      (vh - vb * k / q + k * k) / a0,
      2.0 * (k * k - 1.0) / a0,
      (1.0 - k / q + k * k) / a0,
    );
  }

  static _BiquadCoeffs _computeRlbFilter(double fs) {
    const f0 = 38.13547087602444;
    const q = 0.5003270373238773;
    final k = math.tan(math.pi * f0 / fs);
    final denom = 1.0 + k / q + k * k;
    return _BiquadCoeffs(
      1.0,
      -2.0,
      1.0,
      2.0 * (k * k - 1.0) / denom,
      (1.0 - k / q + k * k) / denom,
    );
  }
}
