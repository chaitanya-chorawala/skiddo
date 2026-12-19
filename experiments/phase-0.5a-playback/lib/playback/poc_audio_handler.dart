import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import '../logging/diagnostic_logger.dart';
import '../models/poc_track.dart';
import 'dual_deck_engine.dart';
import 'playback_state_gate.dart';

/// Bridges `audio_service` lock-screen, notification, and Bluetooth commands
/// to [DualDeckEngine].
///
/// - Never emits a fake `playing: true` state.
/// - Throttles `playbackState.add(...)` via [PlaybackStatePublishGate] so
///   `MediaSessionService` receives only meaningful state, seek, track, and
///   queue updates (never every `positionStream` or `fade_tick`).
class PocAudioHandler extends BaseAudioHandler with SeekHandler {
  PocAudioHandler({required this.logger}) {
    engine = DualDeckEngine(
      logger: logger,
      onMediaItemChanged: _publishMediaItem,
      onStateChanged: _publishSnapshot,
    );
  }

  final DiagnosticLogger logger;
  late final DualDeckEngine engine;

  final PlaybackStatePublishGate _publishGate = PlaybackStatePublishGate();
  final Stopwatch _clock = Stopwatch()..start();

  final StreamController<EngineSnapshot> _snapshotController =
      StreamController<EngineSnapshot>.broadcast();
  Stream<EngineSnapshot> get snapshotStream => _snapshotController.stream;

  EngineSnapshot? latestSnapshot;
  int get playbackStatePublishCount => _publishGate.publishCount;

  Future<void> initialize({
    required bool stopForegroundOnPause,
    required bool androidApplyAudioAttributes,
  }) async {
    await engine.init(
      stopForegroundOnPause: stopForegroundOnPause,
      androidApplyAudioAttributes: androidApplyAudioAttributes,
    );
    final first = engine.tracks.first;
    _publishMediaItem(first, 0);
  }

  void _publishMediaItem(PocTrack track, int index) {
    // Only update MediaItem here. Do NOT force a PlaybackState publish from
    // `latestSnapshot`, which can still hold the previous track's queueIndex
    // and position before DualDeckEngine calls `_emit()`. The immediately
    // following `_publishSnapshot()` publishes PlaybackState once via the gate.
    mediaItem.add(
      MediaItem(
        id: track.id,
        title: track.title,
        artist: 'Skiddo Phase 0.5a Synthetic Fixture',
        album: track.format,
        duration: track.expectedDuration > Duration.zero
            ? track.expectedDuration
            : null,
      ),
    );
  }

  /// Exposed strictly for unit testing MediaItem + PlaybackState sync ordering.
  void debugApplyMediaItemAndSnapshot({
    required PocTrack track,
    required int index,
    required EngineSnapshot snapshot,
  }) {
    _publishMediaItem(track, index);
    _publishSnapshot(snapshot);
  }

  void _publishSnapshot(EngineSnapshot snap) {
    latestSnapshot = snap;
    // Always keep the local Flutter UI responsive on the same isolate.
    _snapshotController.add(snap);
    // Gate cross-process MediaSessionService binder IPC updates.
    _maybePublishPlaybackState(snap);
  }

  void _maybePublishPlaybackState(
    EngineSnapshot snap, {
    bool force = false,
    String? overrideReason,
  }) {
    final mappedProcessing = switch (snap.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };

    final reason = _publishGate.shouldPublishReason(
      playing: snap.isPlayingAudible,
      processingState: mappedProcessing,
      queueIndex: snap.currentTrackIndex,
      position: snap.audiblePosition,
      nowMs: _clock.elapsedMilliseconds,
      force: force,
    );

    if (reason == null) return;

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (snap.isPlayingAudible) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: mappedProcessing,
        // Strictly reflects genuine playback state (never fake true for FGS).
        playing: snap.isPlayingAudible,
        speed: snap.isPlayingAudible ? 1.0 : 0.0,
        updatePosition: snap.audiblePosition,
        queueIndex: snap.currentTrackIndex,
      ),
    );

    logger.log('media_session_state_publish', {
      'reason': overrideReason ?? reason,
      'publish_count': _publishGate.publishCount,
      'playing': snap.isPlayingAudible,
      'processing': mappedProcessing.name,
      'queue_index': snap.currentTrackIndex,
      'pos_ms': snap.audiblePosition.inMilliseconds,
    });
  }

  @override
  Future<void> play() => engine.play(source: 'audio_service');

  @override
  Future<void> pause() => engine.pause(source: 'audio_service');

  @override
  Future<void> stop() => engine.stop(source: 'audio_service');

  @override
  Future<void> skipToNext() => engine.skipToNext(source: 'audio_service');

  @override
  Future<void> skipToPrevious() => engine.skipToPrevious(source: 'audio_service');

  @override
  Future<void> seek(Duration position) async {
    await engine.seek(position, source: 'audio_service');
    final snap = latestSnapshot;
    if (snap != null) {
      _maybePublishPlaybackState(snap, force: true, overrideReason: 'explicit_seek');
    }
  }

  Future<void> dispose() async {
    await engine.dispose();
    await _snapshotController.close();
  }
}
