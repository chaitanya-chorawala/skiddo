import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

import 'pcm_models.dart';

/// Streaming STFT feature extractor (`fftea`, Apache-2.0) producing:
/// - Log-compressed positive spectral flux (onset envelope) & onset picks
/// - Spectral centroid, flatness, and bass/mid/high band energy ratios
/// - Long-window (4096-pt) 12-bin L2-normalized chroma pooled at 1 Hz
///
/// Rationale: At 22,050 Hz, a 2048-pt linear FFT yields ~10.77 Hz bins (too
/// coarse for adjacent bass semitones). Chroma uses a 4096-pt window (~5.38 Hz
/// spacing) folded into pitch classes over 65 Hz–2000 Hz.
class StreamingSpectralExtractor {
  StreamingSpectralExtractor({
    required this.sampleRateHz,
    this.stftFftSize = 2048,
    this.stftHopSize = 512,
    this.chromaFftSize = 4096,
    int? chromaHopSize,
  }) : assert(sampleRateHz > 0),
       chromaHopSize = chromaHopSize ?? math.max(1, sampleRateHz ~/ 2),
       _stft = FFT(stftFftSize),
       _chromaFft = FFT(chromaFftSize),
       _stftWindow = _hannWindow(stftFftSize),
       _chromaWindow = _hannWindow(chromaFftSize),
       _stftRing = Float32List(stftFftSize),
       _chromaRing = Float32List(chromaFftSize),
       _stftInput = Float64List(stftFftSize),
       _chromaInput = Float64List(chromaFftSize),
       _prevLogMag = Float64List(stftFftSize ~/ 2 + 1),
       _stftBins = stftFftSize ~/ 2 + 1,
       _chromaBins = chromaFftSize ~/ 2 + 1,
       _chromaBinToPc = _buildChromaMap(
         chromaFftSize ~/ 2 + 1,
         chromaFftSize,
         sampleRateHz,
       ) {
    final binHz = sampleRateHz / stftFftSize;
    _bassLo = math.max(1, (20.0 / binHz).floor());
    _bassHi = math.min(_stftBins - 1, (250.0 / binHz).ceil());
    _midLo = math.min(_stftBins - 1, _bassHi + 1);
    _midHi = math.min(_stftBins - 1, (4000.0 / binHz).ceil());
    _highLo = math.min(_stftBins - 1, _midHi + 1);
    _highHi = math.min(_stftBins - 1, (10000.0 / binHz).ceil());
  }

  final int sampleRateHz;
  final int stftFftSize;
  final int stftHopSize;
  final int chromaFftSize;
  final int chromaHopSize;

  final FFT _stft;
  final FFT _chromaFft;
  final Float64List _stftWindow;
  final Float64List _chromaWindow;
  final Float32List _stftRing;
  final Float32List _chromaRing;
  final Float64List _stftInput;
  final Float64List _chromaInput;
  final Float64List _prevLogMag;
  final int _stftBins;
  final int _chromaBins;
  final Int8List _chromaBinToPc;

  late final int _bassLo, _bassHi, _midLo, _midHi, _highLo, _highHi;

  int _stftFilled = 0;
  int _stftCursor = 0;
  int _stftHopAccum = 0;
  bool _hasPrevMag = false;

  int _chromaFilled = 0;
  int _chromaCursor = 0;
  int _chromaHopAccum = 0;
  int _totalSamples = 0;

  final List<double> _onsetEnv = <double>[];
  final List<double> _frameMidEnergy = <double>[];
  double _centroidSum = 0.0;
  double _flatnessSum = 0.0;
  double _bassEnergySum = 0.0;
  double _midEnergySum = 0.0;
  double _highEnergySum = 0.0;
  int _stftFrames = 0;

  // Pool 2 half-second chroma hops into 1-second vectors.
  final Float64List _chromaAccum = Float64List(12);
  int _chromaAccumCount = 0;
  final List<double> _chromaSeconds = <double>[];

  void addSamples(Float32List samples, int count) {
    final sw = stftFftSize;
    final sh = stftHopSize;
    final cw = chromaFftSize;
    final ch = chromaHopSize;

    for (var i = 0; i < count; i++) {
      final raw = samples[i];
      final x = raw.isFinite ? raw : 0.0;
      _totalSamples++;

      // STFT ring
      _stftRing[_stftCursor] = x;
      _stftCursor = (_stftCursor + 1) % sw;
      if (_stftFilled < sw) {
        _stftFilled++;
        if (_stftFilled == sw) {
          _processStftFrame();
          _stftHopAccum = 0;
        }
      } else {
        _stftHopAccum++;
        if (_stftHopAccum >= sh) {
          _processStftFrame();
          _stftHopAccum = 0;
        }
      }

      // Long-window chroma ring
      _chromaRing[_chromaCursor] = x;
      _chromaCursor = (_chromaCursor + 1) % cw;
      if (_chromaFilled < cw) {
        _chromaFilled++;
        if (_chromaFilled == cw) {
          _processChromaFrame();
          _chromaHopAccum = 0;
        }
      } else {
        _chromaHopAccum++;
        if (_chromaHopAccum >= ch) {
          _processChromaFrame();
          _chromaHopAccum = 0;
        }
      }
    }
  }

  void _processStftFrame() {
    final n = stftFftSize;
    var idx = _stftCursor; // oldest sample when ring is full
    for (var i = 0; i < n; i++) {
      _stftInput[i] = _stftRing[idx] * _stftWindow[i];
      idx++;
      if (idx == n) idx = 0;
    }

    final freq = _stft.realFft(_stftInput);
    final binHz = sampleRateHz / n;

    var flux = 0.0;
    var magSum = 0.0;
    var weightedFreqSum = 0.0;
    var logMagSum = 0.0;
    var flatCount = 0;
    var bassE = 0.0;
    var midE = 0.0;
    var highE = 0.0;

    for (var k = 0; k < _stftBins; k++) {
      final c = freq[k];
      final magSq = c.x * c.x + c.y * c.y;
      final mag = math.sqrt(magSq);
      final logMag = math.log(1.0 + 10.0 * mag);
      if (_hasPrevMag) {
        final diff = logMag - _prevLogMag[k];
        if (diff > 0.0) flux += diff;
      }
      _prevLogMag[k] = logMag;

      if (k > 0) {
        magSum += mag;
        weightedFreqSum += (k * binHz) * mag;
        logMagSum += math.log(mag + 1e-10);
        flatCount++;
      }

      if (k >= _bassLo && k <= _bassHi) {
        bassE += magSq;
      } else if (k >= _midLo && k <= _midHi) {
        midE += magSq;
      } else if (k >= _highLo && k <= _highHi) {
        highE += magSq;
      }
    }

    _hasPrevMag = true;
    _onsetEnv.add(flux);
    _frameMidEnergy.add(midE);
    _bassEnergySum += bassE;
    _midEnergySum += midE;
    _highEnergySum += highE;

    if (magSum > 1e-10) {
      _centroidSum += weightedFreqSum / magSum;
      final arithMean = magSum / math.max(1, flatCount);
      final geomMean = math.exp(logMagSum / math.max(1, flatCount));
      _flatnessSum += (geomMean / (arithMean + 1e-12)).clamp(0.0, 1.0);
    }
    _stftFrames++;
  }

  void _processChromaFrame() {
    final n = chromaFftSize;
    var idx = _chromaCursor;
    for (var i = 0; i < n; i++) {
      _chromaInput[i] = _chromaRing[idx] * _chromaWindow[i];
      idx++;
      if (idx == n) idx = 0;
    }

    final freq = _chromaFft.realFft(_chromaInput);
    final local = Float64List(12);
    for (var k = 1; k < _chromaBins; k++) {
      final pc = _chromaBinToPc[k];
      if (pc < 0) continue;
      final c = freq[k];
      final magSq = c.x * c.x + c.y * c.y;
      local[pc] += magSq;
    }

    for (var p = 0; p < 12; p++) {
      _chromaAccum[p] += local[p];
    }
    _chromaAccumCount++;

    final hopsPerSecond = math.max(1, (sampleRateHz / chromaHopSize).round());
    if (_chromaAccumCount >= hopsPerSecond) {
      _flushChromaSecond();
    }
  }

  void _flushChromaSecond() {
    if (_chromaAccumCount == 0) return;
    var normSq = 0.0;
    for (var p = 0; p < 12; p++) {
      final v = math.sqrt(_chromaAccum[p] / _chromaAccumCount);
      _chromaAccum[p] = v;
      normSq += v * v;
    }
    final inv = normSq > 1e-12 ? 1.0 / math.sqrt(normSq) : 0.0;
    for (var p = 0; p < 12; p++) {
      _chromaSeconds.add(_chromaAccum[p] * inv);
      _chromaAccum[p] = 0.0;
    }
    _chromaAccumCount = 0;
  }

  SpectralFeaturesSummary finalize() {
    if (_chromaAccumCount > 0) {
      _flushChromaSecond();
    }

    final frameRateHz = sampleRateHz / stftHopSize;
    final onsetEnv = Float32List.fromList(_onsetEnv);
    final frameMid = Float32List.fromList(_frameMidEnergy);
    final onsetTimes = _pickOnsets(onsetEnv, frameRateHz);
    final durationSec = _totalSamples / sampleRateHz;
    final onsetDensity = durationSec > 0.0
        ? onsetTimes.length / durationSec
        : 0.0;

    final totalBandE = _bassEnergySum + _midEnergySum + _highEnergySum;
    final bassRatio = totalBandE > 1e-12 ? _bassEnergySum / totalBandE : 0.0;
    final midRatio = totalBandE > 1e-12 ? _midEnergySum / totalBandE : 0.0;
    final highRatio = totalBandE > 1e-12 ? _highEnergySum / totalBandE : 0.0;

    final meanCentroid = _stftFrames > 0 ? _centroidSum / _stftFrames : 0.0;
    final meanFlatness = _stftFrames > 0 ? _flatnessSum / _stftFrames : 0.0;

    return SpectralFeaturesSummary(
      onsetEnvelope: onsetEnv,
      onsetTimesSec: onsetTimes,
      onsetDensityPerSec: onsetDensity,
      meanCentroidHz: meanCentroid,
      meanFlatness: meanFlatness,
      bassRatio: bassRatio,
      midRatio: midRatio,
      highRatio: highRatio,
      frameMidEnergy: frameMid,
      chromaSeconds: Float32List.fromList(_chromaSeconds),
      stftFftSize: stftFftSize,
      stftHopSize: stftHopSize,
      chromaFftSize: chromaFftSize,
      chromaHopSize: chromaHopSize,
      frameRateHz: frameRateHz,
      chromaRateHz:
          sampleRateHz /
          math.max(
            1,
            chromaHopSize * math.max(1, (sampleRateHz / chromaHopSize).round()),
          ),
    );
  }

  /// Adaptive local-peak picker on the onset strength envelope.
  List<double> _pickOnsets(Float32List env, double frameRateHz) {
    final n = env.length;
    if (n < 5) return const <double>[];
    final maxVal = env.fold<double>(0.0, (a, b) => b > a ? b : a);
    if (maxVal < 1e-4) return const <double>[];

    final minGapFrames = math.max(1, (0.06 * frameRateHz).round());
    final halfWin = math.max(2, (0.20 * frameRateHz).round());
    final absFloor = maxVal * 0.12;
    final times = <double>[];
    var lastIdx = -minGapFrames;

    for (var i = 1; i < n - 1; i++) {
      final v = env[i];
      if (v <= absFloor || v < env[i - 1] || v < env[i + 1]) continue;
      if (i - lastIdx < minGapFrames) continue;

      final lo = math.max(0, i - halfWin);
      final hi = math.min(n - 1, i + halfWin);
      var sum = 0.0;
      for (var j = lo; j <= hi; j++) {
        sum += env[j];
      }
      final localMean = sum / (hi - lo + 1);
      if (v > localMean * 1.35 + absFloor * 0.5) {
        times.add((i * stftHopSize) / sampleRateHz);
        lastIdx = i;
      }
    }
    return times;
  }

  static Float64List _hannWindow(int size) {
    final w = Float64List(size);
    if (size <= 1) {
      if (size == 1) w[0] = 1.0;
      return w;
    }
    final factor = (2.0 * math.pi) / (size - 1);
    for (var i = 0; i < size; i++) {
      w[i] = 0.5 * (1.0 - math.cos(factor * i));
    }
    return w;
  }

  static Int8List _buildChromaMap(int bins, int fftSize, int sampleRateHz) {
    final map = Int8List(bins);
    for (var k = 0; k < bins; k++) {
      final freq = (k * sampleRateHz) / fftSize;
      if (freq < 65.0 || freq > 2000.0) {
        map[k] = -1;
        continue;
      }
      final midi = 69.0 + 12.0 * (math.log(freq / 440.0) / math.ln2);
      final pc = midi.round() % 12;
      map[k] = pc < 0 ? pc + 12 : pc;
    }
    return map;
  }
}
