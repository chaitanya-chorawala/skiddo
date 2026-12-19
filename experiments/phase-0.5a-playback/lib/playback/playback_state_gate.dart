import 'package:audio_service/audio_service.dart';

/// Pure-Dart gate deciding when `audio_service`'s `playbackState.add(...)`
/// should actually fire across the Android `MediaSessionService` binder.
///
/// Android interpolates media playback position smoothly using `position`,
/// `speed`, and `updateTime`. Publishing on every `positionStream` or
/// `fade_tick` spams `MediaSessionService: onSessionPlaybackStateChanged`
/// every few milliseconds.
class PlaybackStatePublishGate {
  PlaybackStatePublishGate({
    this.positionDiscontinuityThreshold = const Duration(milliseconds: 750),
  });

  final Duration positionDiscontinuityThreshold;

  bool? _lastPlaying;
  AudioProcessingState? _lastProcessingState;
  int? _lastQueueIndex;
  Duration? _lastPosition;
  int? _lastEmitMs;
  double? _lastSpeed;

  int publishCount = 0;

  /// Returns a non-null reason string when a new `playbackState` must be
  /// published, or `null` when the update should be suppressed.
  String? shouldPublishReason({
    required bool playing,
    required AudioProcessingState processingState,
    required int queueIndex,
    required Duration position,
    required int nowMs,
    bool force = false,
  }) {
    final speed = playing ? 1.0 : 0.0;
    String? reason;

    if (force) {
      reason = 'forced';
    } else if (_lastPlaying == null) {
      reason = 'initial';
    } else if (playing != _lastPlaying) {
      reason = 'playing_changed';
    } else if (processingState != _lastProcessingState) {
      reason = 'processing_changed';
    } else if (queueIndex != _lastQueueIndex) {
      reason = 'queue_index_changed';
    } else if (speed != _lastSpeed) {
      reason = 'speed_changed';
    } else if (_lastPosition != null && _lastEmitMs != null) {
      final elapsedMs = (nowMs - _lastEmitMs!).clamp(0, 60 * 60 * 1000);
      final expectedMs =
          _lastPosition!.inMilliseconds + (elapsedMs * speed).round();
      final driftMs = (position.inMilliseconds - expectedMs).abs();
      if (driftMs >= positionDiscontinuityThreshold.inMilliseconds) {
        reason = 'position_discontinuity';
      }
    }

    if (reason != null) {
      _lastPlaying = playing;
      _lastProcessingState = processingState;
      _lastQueueIndex = queueIndex;
      _lastPosition = position;
      _lastEmitMs = nowMs;
      _lastSpeed = speed;
      publishCount++;
    }
    return reason;
  }

  void reset() {
    _lastPlaying = null;
    _lastProcessingState = null;
    _lastQueueIndex = null;
    _lastPosition = null;
    _lastEmitMs = null;
    _lastSpeed = null;
  }
}
