import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skiddo_playback_poc/logging/diagnostic_logger.dart';
import 'package:skiddo_playback_poc/models/poc_track.dart';
import 'package:skiddo_playback_poc/playback/dual_deck_engine.dart';
import 'package:skiddo_playback_poc/playback/poc_audio_handler.dart';

EngineSnapshot _makeSnapshot({
  required PocTrack track,
  required int trackIndex,
  required Duration position,
  bool playing = true,
  ProcessingState processingState = ProcessingState.ready,
}) {
  final activeDeck = DeckSnapshot(
    id: DeckId.a,
    track: track,
    processingState: processingState,
    playing: playing,
    position: position,
    duration: track.expectedDuration,
    volume: 1.0,
  );
  final standbyDeck = const DeckSnapshot(
    id: DeckId.b,
    track: null,
    processingState: ProcessingState.idle,
    playing: false,
    position: Duration.zero,
    duration: Duration.zero,
    volume: 0.0,
  );
  return EngineSnapshot(
    mode: playing ? EngineMode.singlePlaying : EngineMode.paused,
    activeDeck: DeckId.a,
    deckA: activeDeck,
    deckB: standbyDeck,
    currentTrackIndex: trackIndex,
    currentTrack: track,
    fadeDuration: Duration.zero,
    tickIntervalMs: 30,
    retireMode: RetireMode.stop,
    fadeProgress: 0.0,
    duckFactor: 1.0,
    commandGeneration: 1,
    transitionsCompleted: trackIndex,
    errorCount: 0,
    jitterP50Ms: 0.0,
    jitterP95Ms: 0.0,
    jitterMaxMs: 0.0,
    autoLoopSoak: true,
    lastEventNote: 'test',
    appLifecycle: 'resumed',
    sessionActive: true,
    nativePssMb: 0.0,
    audioServiceForeground: true,
    isPlayingAudible: playing,
    audiblePosition: position,
    audibleDuration: track.expectedDuration,
    processingState: processingState,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'gapless track change publishes consistent MediaItem and single PlaybackState',
    () async {
      final logger = DiagnosticLogger();
      final handler = PocAudioHandler(logger: logger);

      final mediaItems = <MediaItem?>[];
      final playbackStates = <PlaybackState>[];
      final itemSub = handler.mediaItem.listen(mediaItems.add);
      final stateSub = handler.playbackState.skip(1).listen(playbackStates.add);

      final track0 = kPocFixtures[0];
      final track1 = kPocFixtures[1];

      // 1. Initial track 0 playing near end (17.5 s).
      handler.debugApplyMediaItemAndSnapshot(
        track: track0,
        index: 0,
        snapshot: _makeSnapshot(
          track: track0,
          trackIndex: 0,
          position: const Duration(milliseconds: 17500),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(mediaItems.last?.id, track0.id);
      expect(playbackStates.length, 1);
      expect(playbackStates.last.queueIndex, 0);
      expect(playbackStates.last.updatePosition, const Duration(milliseconds: 17500));

      // 2. Gapless advance to track 1 at position 0:
      //    MUST NOT emit stale queueIndex=0/pos=17500ms first, and MUST emit
      //    exactly ONE PlaybackState update matching track 1.
      handler.debugApplyMediaItemAndSnapshot(
        track: track1,
        index: 1,
        snapshot: _makeSnapshot(
          track: track1,
          trackIndex: 1,
          position: Duration.zero,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(mediaItems.last?.id, track1.id);
      expect(playbackStates.length, 2);
      expect(playbackStates.last.queueIndex, 1);
      expect(playbackStates.last.updatePosition, Duration.zero);
      expect(playbackStates.last.playing, isTrue);
      expect(playbackStates.last.speed, 1.0);
      expect(handler.playbackStatePublishCount, 2);

      // 3. Steady-state position tick on track 1 MUST still be throttled.
      handler.engine.onStateChanged(
        _makeSnapshot(
          track: track1,
          trackIndex: 1,
          position: const Duration(milliseconds: 120),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(playbackStates.length, 2);
      expect(handler.playbackStatePublishCount, 2);

      await itemSub.cancel();
      await stateSub.cancel();
      logger.dispose();
    },
  );
}
