import 'package:flutter/material.dart';

import '../logging/diagnostic_logger.dart';
import '../models/poc_track.dart';
import '../playback/dual_deck_engine.dart';
import '../playback/poc_audio_handler.dart';

class PocScreen extends StatelessWidget {
  const PocScreen({
    super.key,
    required this.handler,
    required this.logger,
    required this.stopForegroundOnPause,
  });

  final PocAudioHandler handler;
  final DiagnosticLogger logger;
  final bool stopForegroundOnPause;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Skiddo 0.5a Playback PoC'),
        actions: [
          IconButton(
            tooltip: 'Flush & log runtime snapshot',
            onPressed: () async {
              await handler.engine.flushLogs();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Flushed ${logger.eventCount} events to ${logger.logFilePath ?? ''}',
                    ),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            },
            icon: const Icon(Icons.save_alt),
          ),
        ],
      ),
      body: StreamBuilder<EngineSnapshot>(
        stream: handler.snapshotStream,
        initialData: handler.latestSnapshot,
        builder: (context, snapshot) {
          final snap = snapshot.data;
          if (snap == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _StatusBanner(
                snap: snap,
                stopForegroundOnPause: stopForegroundOnPause,
              ),
              const SizedBox(height: 10),
              _DeckCard(
                label: 'DECK A',
                deck: snap.deckA,
                isActive: snap.activeDeck == DeckId.a,
              ),
              const SizedBox(height: 8),
              _DeckCard(
                label: 'DECK B',
                deck: snap.deckB,
                isActive: snap.activeDeck == DeckId.b,
              ),
              const SizedBox(height: 10),
              _SeekAndControls(handler: handler, snap: snap),
              const SizedBox(height: 10),
              _ConfigPanel(handler: handler, snap: snap),
              const SizedBox(height: 10),
              _TelemetryPanel(snap: snap, logger: logger),
              const SizedBox(height: 10),
              _FixtureQueuePanel(handler: handler, snap: snap),
              const SizedBox(height: 10),
              _LogTailPanel(logger: logger),
            ],
          );
        },
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.snap,
    required this.stopForegroundOnPause,
  });

  final EngineSnapshot snap;
  final bool stopForegroundOnPause;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              snap.currentTrack?.title ?? 'No track',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _Chip('Mode: ${snap.mode.name}'),
                _Chip('FGS: ${snap.audioServiceForeground ? "YES" : "NO"}'),
                _Chip('Focus: ${snap.sessionActive ? "ACTIVE" : "OFF"}'),
                _Chip('Duck: ${snap.duckFactor.toStringAsFixed(2)}×'),
                _Chip('StopFG: $stopForegroundOnPause'),
                _Chip('Life: ${snap.appLifecycle}'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              snap.lastEventNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (snap.mode == EngineMode.crossfading || snap.fadeProgress > 0) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: snap.fadeProgress.clamp(0.0, 1.0)),
              Text(
                'Transition t = ${snap.fadeProgress.toStringAsFixed(3)}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeckCard extends StatelessWidget {
  const _DeckCard({
    required this.label,
    required this.deck,
    required this.isActive,
  });

  final String label;
  final DeckSnapshot deck;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isActive ? cs.primary : cs.outlineVariant,
          width: isActive ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '$label ${isActive ? "(ACTIVE)" : "(STANDBY)"}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isActive ? cs.primary : null,
                  ),
                ),
                const Spacer(),
                Text(
                  '${deck.processingState.name} · ${deck.playing ? "PLAY" : "STOP"}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              deck.track?.title ?? '—',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Pos: ${_fmt(deck.position)} / ${_fmt(deck.duration)} · Vol: ${deck.volume.toStringAsFixed(3)}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            if (deck.lastError != null) ...[
              const SizedBox(height: 4),
              Text(
                'Err: ${deck.lastError}',
                style: TextStyle(color: cs.error, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SeekAndControls extends StatelessWidget {
  const _SeekAndControls({required this.handler, required this.snap});

  final PocAudioHandler handler;
  final EngineSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final durMs = snap.audibleDuration.inMilliseconds;
    final posMs = snap.audiblePosition.inMilliseconds.clamp(
      0,
      durMs > 0 ? durMs : 1,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Slider(
              value: posMs.toDouble(),
              min: 0,
              max: (durMs > 0 ? durMs : 1).toDouble(),
              onChanged: durMs > 0
                  ? (v) => handler.seek(Duration(milliseconds: v.round()))
                  : null,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(snap.audiblePosition), style: const TextStyle(fontSize: 11)),
                Text(_fmt(snap.audibleDuration), style: const TextStyle(fontSize: 11)),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton.filledTonal(
                  onPressed: handler.skipToPrevious,
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton.filled(
                  iconSize: 32,
                  onPressed: snap.isPlayingAudible ? handler.pause : handler.play,
                  icon: Icon(
                    snap.isPlayingAudible ? Icons.pause : Icons.play_arrow,
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: handler.skipToNext,
                  icon: const Icon(Icons.skip_next),
                ),
                IconButton.outlined(
                  onPressed: handler.stop,
                  icon: const Icon(Icons.stop),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonal(
                  onPressed: handler.engine.runRapidNextStressTest,
                  child: const Text('Rapid Next ×10'),
                ),
                OutlinedButton(
                  onPressed: () {
                    final idx = handler.engine.tracks.indexWhere((t) => t.isCorrupt);
                    if (idx >= 0) handler.engine.jumpToTrack(idx, source: 'corrupt_btn');
                  },
                  child: const Text('Test Corrupt'),
                ),
                OutlinedButton(
                  onPressed: () {
                    final idx = handler.engine.tracks.indexWhere((t) => t.isMissing);
                    if (idx >= 0) handler.engine.jumpToTrack(idx, source: 'missing_btn');
                  },
                  child: const Text('Test Missing'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfigPanel extends StatelessWidget {
  const _ConfigPanel({required this.handler, required this.snap});

  final PocAudioHandler handler;
  final EngineSnapshot snap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Experiment Controls', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final sec in [0, 4, 8])
                  ChoiceChip(
                    label: Text(sec == 0 ? '0s Gapless' : '${sec}s Fade'),
                    selected: snap.fadeDuration.inSeconds == sec,
                    onSelected: (_) => handler.engine.setFadeDuration(Duration(seconds: sec)),
                  ),
                for (final ms in [30, 50])
                  ChoiceChip(
                    label: Text('${ms}ms Tick'),
                    selected: snap.tickIntervalMs == ms,
                    onSelected: (_) => handler.engine.setTickIntervalMs(ms),
                  ),
                for (final mode in RetireMode.values)
                  ChoiceChip(
                    label: Text('Retire: ${mode.name}'),
                    selected: snap.retireMode == mode,
                    onSelected: (_) => handler.engine.setRetireMode(mode),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Auto-loop queue (20+ transitions soak)'),
              value: snap.autoLoopSoak,
              onChanged: handler.engine.setAutoLoopSoak,
            ),
          ],
        ),
      ),
    );
  }
}

class _TelemetryPanel extends StatelessWidget {
  const _TelemetryPanel({required this.snap, required this.logger});

  final EngineSnapshot snap;
  final DiagnosticLogger logger;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Telemetry (Jitter is Diagnostic Only)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Transitions: ${snap.transitionsCompleted} · Errors: ${snap.errorCount} · Gen: ${snap.commandGeneration}\n'
              'Jitter p50/p95/max: ${snap.jitterP50Ms.toStringAsFixed(1)} / '
              '${snap.jitterP95Ms.toStringAsFixed(1)} / '
              '${snap.jitterMaxMs.toStringAsFixed(1)} ms\n'
              'Native PSS: ${snap.nativePssMb.toStringAsFixed(1)} MB · Events: ${logger.eventCount}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _FixtureQueuePanel extends StatelessWidget {
  const _FixtureQueuePanel({required this.handler, required this.snap});

  final PocAudioHandler handler;
  final EngineSnapshot snap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Text('Synthetic Fixtures', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (var i = 0; i < kPocFixtures.length; i++)
            ListTile(
              dense: true,
              selected: i == snap.currentTrackIndex,
              leading: Icon(
                kPocFixtures[i].isNormalPlayable
                    ? Icons.audiotrack
                    : Icons.warning_amber_rounded,
                size: 18,
              ),
              title: Text(kPocFixtures[i].title, style: const TextStyle(fontSize: 13)),
              onTap: () => handler.engine.jumpToTrack(i, source: 'queue_tap'),
            ),
        ],
      ),
    );
  }
}

class _LogTailPanel extends StatelessWidget {
  const _LogTailPanel({required this.logger});

  final DiagnosticLogger logger;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: logger,
      builder: (context, _) {
        final lines = logger.recentLines.take(25).toList();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Recent Events', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  lines.join('\n'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }
}

String _fmt(Duration d) {
  final totalSec = d.inSeconds;
  final m = (totalSec ~/ 60).toString().padLeft(2, '0');
  final s = (totalSec % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
