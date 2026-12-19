import 'dart:math' as math;

/// Calculated gains for outgoing and incoming decks at normalized progress `t`.
class EqualPowerGains {
  const EqualPowerGains({required this.outgoing, required this.incoming});

  final double outgoing;
  final double incoming;
}

/// Pure-Dart equal-power crossfade and trigger math for Phase 0.5a.
class CrossfadeMath {
  const CrossfadeMath._();

  /// Computes equal-power cosine/sine gains scaled by centralized [duckFactor].
  ///
  /// For any `t` in `[0, 1]` and `duckFactor == 1`:
  /// `outgoing^2 + incoming^2 == 1.0`.
  /// When ducking (`duckFactor < 1`), the relative ratio `outgoing / incoming`
  /// is preserved exactly.
  static EqualPowerGains equalPower({
    required double progress,
    double duckFactor = 1.0,
  }) {
    final t = progress.clamp(0.0, 1.0);
    final duck = duckFactor.clamp(0.0, 1.0);
    final angle = t * (math.pi / 2.0);
    return EqualPowerGains(
      outgoing: math.cos(angle) * duck,
      incoming: math.sin(angle) * duck,
    );
  }

  /// Effective crossfade duration clamped safely for short tracks so fades
  /// never exceed half the track length (unless the track itself is zero).
  static Duration effectiveFadeDuration({
    required Duration trackDuration,
    required Duration configuredFade,
  }) {
    if (configuredFade <= Duration.zero || trackDuration <= Duration.zero) {
      return Duration.zero;
    }
    final maxAllowed = Duration(milliseconds: trackDuration.inMilliseconds ~/ 2);
    if (maxAllowed <= Duration.zero) {
      return Duration.zero;
    }
    return configuredFade <= maxAllowed ? configuredFade : maxAllowed;
  }

  /// Remaining time threshold at which the standby deck should begin pre-loading.
  /// Guaranteed non-negative and never longer than the track itself.
  static Duration cueLeadTime({
    required Duration trackDuration,
    required Duration effectiveFade,
    Duration preloadMargin = const Duration(milliseconds: 2500),
  }) {
    if (trackDuration <= Duration.zero) {
      return Duration.zero;
    }
    final desired = effectiveFade + preloadMargin;
    final maxLead = Duration(
      milliseconds: (trackDuration.inMilliseconds * 0.85).round(),
    );
    return desired <= maxLead ? desired : maxLead;
  }

  /// Computes percentile from a non-empty list of numeric samples.
  static double percentile(List<double> samples, double p) {
    if (samples.isEmpty) return 0.0;
    final sorted = List<double>.from(samples)..sort();
    final clamped = p.clamp(0.0, 1.0);
    final index = ((sorted.length - 1) * clamped).round();
    return sorted[index];
  }
}

/// Guards async operations against stale continuations when rapid Next/Seek
/// commands invalidate an in-flight cue or crossfade.
class CommandGenerationGuard {
  int _current = 0;

  int get current => _current;

  int next() => ++_current;

  bool isCurrent(int generation) => generation == _current;
}
