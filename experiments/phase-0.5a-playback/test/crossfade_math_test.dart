import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:skiddo_playback_poc/playback/crossfade_math.dart';

void main() {
  group('CrossfadeMath.equalPower', () {
    test('preserves unit power across normalized progress', () {
      for (var i = 0; i <= 20; i++) {
        final t = i / 20.0;
        final gains = CrossfadeMath.equalPower(progress: t);
        final power =
            (gains.outgoing * gains.outgoing) + (gains.incoming * gains.incoming);
        expect(power, closeTo(1.0, 1e-9));
      }
    });

    test('matches exact endpoints and midpoint', () {
      final start = CrossfadeMath.equalPower(progress: 0.0);
      expect(start.outgoing, closeTo(1.0, 1e-9));
      expect(start.incoming, closeTo(0.0, 1e-9));

      final mid = CrossfadeMath.equalPower(progress: 0.5);
      expect(mid.outgoing, closeTo(math.sqrt(0.5), 1e-9));
      expect(mid.incoming, closeTo(math.sqrt(0.5), 1e-9));

      final end = CrossfadeMath.equalPower(progress: 1.0);
      expect(end.outgoing, closeTo(0.0, 1e-9));
      expect(end.incoming, closeTo(1.0, 1e-9));
    });

    test('preserves relative gain ratio when ducking both decks', () {
      const duck = 0.25;
      for (final t in [0.2, 0.35, 0.5, 0.7, 0.85]) {
        final unducked = CrossfadeMath.equalPower(progress: t, duckFactor: 1.0);
        final ducked = CrossfadeMath.equalPower(progress: t, duckFactor: duck);
        expect(ducked.outgoing, closeTo(unducked.outgoing * duck, 1e-9));
        expect(ducked.incoming, closeTo(unducked.incoming * duck, 1e-9));
        expect(
          ducked.outgoing / ducked.incoming,
          closeTo(unducked.outgoing / unducked.incoming, 1e-9),
        );
      }
    });

    test('clamps out-of-range progress and duck factor safely', () {
      final low = CrossfadeMath.equalPower(progress: -1.0, duckFactor: -0.5);
      expect(low.outgoing, 0.0);
      expect(low.incoming, 0.0);

      final high = CrossfadeMath.equalPower(progress: 2.0, duckFactor: 3.0);
      expect(high.outgoing, closeTo(0.0, 1e-9));
      expect(high.incoming, closeTo(1.0, 1e-9));
    });
  });

  group('CrossfadeMath short-track and cue timing', () {
    test('clamps effective fade to half of short track duration', () {
      final fade = CrossfadeMath.effectiveFadeDuration(
        trackDuration: const Duration(seconds: 10),
        configuredFade: const Duration(seconds: 8),
      );
      expect(fade, const Duration(seconds: 5));
    });

    test('returns zero fade when gapless (0s) or empty duration', () {
      expect(
        CrossfadeMath.effectiveFadeDuration(
          trackDuration: const Duration(seconds: 18),
          configuredFade: Duration.zero,
        ),
        Duration.zero,
      );
      expect(
        CrossfadeMath.effectiveFadeDuration(
          trackDuration: Duration.zero,
          configuredFade: const Duration(seconds: 4),
        ),
        Duration.zero,
      );
    });

    test('cue lead time never exceeds track length and is non-negative', () {
      final lead = CrossfadeMath.cueLeadTime(
        trackDuration: const Duration(seconds: 10),
        effectiveFade: const Duration(seconds: 5),
        preloadMargin: const Duration(seconds: 8),
      );
      expect(lead.inMilliseconds, greaterThanOrEqualTo(0));
      expect(lead.inMilliseconds, lessThanOrEqualTo(8500));
    });
  });

  group('CrossfadeMath.percentile', () {
    test('handles empty and unsorted samples', () {
      expect(CrossfadeMath.percentile([], 0.95), 0.0);
      expect(CrossfadeMath.percentile([50, 10, 30, 20, 40], 0.5), 30);
      expect(CrossfadeMath.percentile([50, 10, 30, 20, 40], 1.0), 50);
    });
  });

  group('CommandGenerationGuard', () {
    test('invalidates prior generations when a new command arrives', () {
      final guard = CommandGenerationGuard();
      final g1 = guard.next();
      expect(guard.isCurrent(g1), isTrue);

      final g2 = guard.next();
      expect(guard.isCurrent(g1), isFalse);
      expect(guard.isCurrent(g2), isTrue);
    });
  });
}
