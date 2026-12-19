import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skiddo_playback_poc/playback/playback_state_gate.dart';

void main() {
  group('PlaybackStatePublishGate', () {
    test('publishes initial state and suppresses steady-state position ticks', () {
      final gate = PlaybackStatePublishGate();

      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(milliseconds: 0),
          nowMs: 1000,
        ),
        'initial',
      );

      // Simulate 50 position ticks at 30 ms intervals with normal playback progress.
      for (var i = 1; i <= 50; i++) {
        final ms = i * 30;
        expect(
          gate.shouldPublishReason(
            playing: true,
            processingState: AudioProcessingState.ready,
            queueIndex: 0,
            position: Duration(milliseconds: ms),
            nowMs: 1000 + ms,
          ),
          isNull,
        );
      }

      expect(gate.publishCount, 1);
    });

    test('publishes on playing, processingState, and queueIndex changes', () {
      final gate = PlaybackStatePublishGate();
      gate.shouldPublishReason(
        playing: false,
        processingState: AudioProcessingState.idle,
        queueIndex: 0,
        position: Duration.zero,
        nowMs: 0,
      );

      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.idle,
          queueIndex: 0,
          position: Duration.zero,
          nowMs: 50,
        ),
        'playing_changed',
      );

      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(milliseconds: 50),
          nowMs: 100,
        ),
        'processing_changed',
      );

      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 1,
          position: Duration.zero,
          nowMs: 200,
        ),
        'queue_index_changed',
      );

      expect(gate.publishCount, 4);
    });

    test('publishes on position discontinuity (seek) and forced updates', () {
      final gate = PlaybackStatePublishGate();
      gate.shouldPublishReason(
        playing: true,
        processingState: AudioProcessingState.ready,
        queueIndex: 0,
        position: const Duration(seconds: 5),
        nowMs: 5000,
      );

      // Small jitter within threshold is suppressed.
      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(milliseconds: 5250),
          nowMs: 5100,
        ),
        isNull,
      );

      // Large jump triggers position_discontinuity.
      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(seconds: 30),
          nowMs: 5200,
        ),
        'position_discontinuity',
      );

      // Force bypasses suppression.
      expect(
        gate.shouldPublishReason(
          playing: true,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(seconds: 30),
          nowMs: 5210,
          force: true,
        ),
        'forced',
      );

      expect(gate.publishCount, 3);
    });

    test('keeps expected position frozen while paused', () {
      final gate = PlaybackStatePublishGate();
      gate.shouldPublishReason(
        playing: false,
        processingState: AudioProcessingState.ready,
        queueIndex: 0,
        position: const Duration(seconds: 10),
        nowMs: 1000,
      );

      // 5 seconds later while paused at same position -> no publish.
      expect(
        gate.shouldPublishReason(
          playing: false,
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
          position: const Duration(seconds: 10),
          nowMs: 6000,
        ),
        isNull,
      );
      expect(gate.publishCount, 1);
    });
  });
}
