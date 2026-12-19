import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../logging/diagnostic_logger.dart';
import '../models/poc_track.dart';
import 'crossfade_math.dart';

enum DeckId { a, b }

enum EngineMode {
  idle,
  singlePlaying,
  cuingNext,
  crossfading,
  paused,
  interruptedPaused,
  degradedFallback,
  error,
}

enum RetireMode { stop, pauseSeekZero }

class DeckSnapshot {
  const DeckSnapshot({
    required this.id,
    required this.track,
    required this.processingState,
    required this.playing,
    required this.position,
    required this.duration,
    required this.volume,
    this.lastError,
  });

  final DeckId id;
  final PocTrack? track;
  final ProcessingState processingState;
  final bool playing;
  final Duration position;
  final Duration duration;
  final double volume;
  final String? lastError;
}

class EngineSnapshot {
  const EngineSnapshot({
    required this.mode,
    required this.activeDeck,
    required this.deckA,
    required this.deckB,
    required this.currentTrackIndex,
    required this.currentTrack,
    required this.fadeDuration,
    required this.tickIntervalMs,
    required this.retireMode,
    required this.fadeProgress,
    required this.duckFactor,
    required this.commandGeneration,
    required this.transitionsCompleted,
    required this.errorCount,
    required this.jitterP50Ms,
    required this.jitterP95Ms,
    required this.jitterMaxMs,
    required this.autoLoopSoak,
    required this.lastEventNote,
    required this.appLifecycle,
    required this.sessionActive,
    required this.nativePssMb,
    required this.audioServiceForeground,
    required this.isPlayingAudible,
    required this.audiblePosition,
    required this.audibleDuration,
    required this.processingState,
  });

  final EngineMode mode;
  final DeckId activeDeck;
  final DeckSnapshot deckA;
  final DeckSnapshot deckB;
  final int currentTrackIndex;
  final PocTrack? currentTrack;
  final Duration fadeDuration;
  final int tickIntervalMs;
  final RetireMode retireMode;
  final double fadeProgress;
  final double duckFactor;
  final int commandGeneration;
  final int transitionsCompleted;
  final int errorCount;
  final double jitterP50Ms;
  final double jitterP95Ms;
  final double jitterMaxMs;
  final bool autoLoopSoak;
  final String lastEventNote;
  final String appLifecycle;
  final bool sessionActive;
  final double nativePssMb;
  final bool audioServiceForeground;
  final bool isPlayingAudible;
  final Duration audiblePosition;
  final Duration audibleDuration;
  final ProcessingState processingState;
}

/// Callback invoked whenever the audible [PocTrack] changes (including atomic
/// swap at `t >= 0.5` during crossfade) so `audio_service` updates `MediaItem`.
typedef MediaItemChangedCallback = void Function(PocTrack track, int index);

/// Dual-deck `just_audio` playback engine with centralized `audio_session`
/// coordination, equal-power crossfading, command-generation cancellation,
/// explicit disabled Android audio offload, and diagnostic telemetry.
class DualDeckEngine {
  DualDeckEngine({
    required this.logger,
    required this.onMediaItemChanged,
    required this.onStateChanged,
  });

  static const MethodChannel _diagChannel = MethodChannel(
    'dev.skiddo.poc/diagnostics',
  );

  final DiagnosticLogger logger;
  final MediaItemChangedCallback onMediaItemChanged;
  final void Function(EngineSnapshot snapshot) onStateChanged;

  late final AudioPlayer _deckA;
  late final AudioPlayer _deckB;
  AudioSession? _session;

  final List<PocTrack> tracks = List<PocTrack>.from(kPocFixtures);
  final Map<String, String> _localFilePaths = {};
  final CommandGenerationGuard _genGuard = CommandGenerationGuard();
  final List<double> _jitterSamplesMs = [];
  final List<StreamSubscription<Object?>> _subs = [];

  DeckId _activeDeck = DeckId.a;
  PocTrack? _deckATrack;
  PocTrack? _deckBTrack;
  String? _deckAError;
  String? _deckBError;

  EngineMode _mode = EngineMode.idle;
  int _currentTrackIndex = 0;
  int? _cuedTrackIndex;
  Duration _fadeDuration = const Duration(seconds: 4);
  int _tickIntervalMs = 30;
  RetireMode _retireMode = RetireMode.stop;
  bool _autoLoopSoak = true;
  bool _androidApplyAudioAttributes = true;

  double _fadeProgress = 0.0;
  double _duckFactor = 1.0;
  bool _mediaItemSwappedForFade = false;
  bool _sessionActive = false;
  bool _resumeAfterInterruption = false;
  bool _isGaplessLoaded = false;
  bool _initialized = false;
  String _appLifecycle = 'resumed';
  String _lastEventNote = 'Not initialized';

  int _transitionsCompleted = 0;
  int _errorCount = 0;
  double _nativePssMb = 0.0;
  bool _audioServiceForeground = false;

  Timer? _fadeTimer;
  Timer? _memoryTimer;
  final Stopwatch _fadeStopwatch = Stopwatch();
  int _lastTickUs = 0;
  Duration _effectiveFade = Duration.zero;
  double _frozenFadeElapsedMs = 0.0;

  AudioPlayer get _activePlayer => _activeDeck == DeckId.a ? _deckA : _deckB;
  AudioPlayer get _standbyPlayer => _activeDeck == DeckId.a ? _deckB : _deckA;
  DeckId get _standbyDeck => _activeDeck == DeckId.a ? DeckId.b : DeckId.a;

  PocTrack? _trackFor(DeckId id) => id == DeckId.a ? _deckATrack : _deckBTrack;
  void _setTrackFor(DeckId id, PocTrack? track) {
    if (id == DeckId.a) {
      _deckATrack = track;
    } else {
      _deckBTrack = track;
    }
  }

  void _setErrorFor(DeckId id, String? error) {
    if (id == DeckId.a) {
      _deckAError = error;
    } else {
      _deckBError = error;
    }
  }

  AudioPlayer _createDeck(
    DeckId id, {
    required bool androidApplyAudioAttributes,
  }) {
    // Controlled experiment config:
    // - Both decks disable automatic interruption/session handling so one
    //   centralized AudioSession coordinator owns focus & relative ducking.
    // - `androidApplyAudioAttributes` is parameterized via dart-define for
    //   side-by-side comparison (`false` vs `true`) on Pixel 6a.
    // - Android audio offload is explicitly disabled so hardware DSP does not
    //   bypass software setVolume() calls (NOT proof of smooth crossfading).
    return AudioPlayer(
      handleInterruptions: false,
      handleAudioSessionActivation: false,
      androidApplyAudioAttributes: androidApplyAudioAttributes,
      androidAudioOffloadPreferences: const AndroidAudioOffloadPreferences(
        audioOffloadMode: AndroidAudioOffloadMode.disabled,
        isGaplessSupportRequired: false,
        isSpeedChangeSupportRequired: false,
      ),
    );
  }

  Future<void> init({
    bool stopForegroundOnPause = true,
    bool androidApplyAudioAttributes = true,
  }) async {
    if (_initialized) return;
    _androidApplyAudioAttributes = androidApplyAudioAttributes;
    _deckA = _createDeck(
      DeckId.a,
      androidApplyAudioAttributes: androidApplyAudioAttributes,
    );
    _deckB = _createDeck(
      DeckId.b,
      androidApplyAudioAttributes: androidApplyAudioAttributes,
    );

    await _materializeFixtures();
    await _configureAudioSession();
    _attachDeckListeners(DeckId.a, _deckA);
    _attachDeckListeners(DeckId.b, _deckB);

    final deviceInfo = await _readDeviceInfo();
    logger.log('spike_init', {
      ...deviceInfo,
      'offload_mode': 'disabled',
      'handle_interruptions': false,
      'handle_session_activation': false,
      'android_apply_audio_attributes': _androidApplyAudioAttributes,
      'fade_s': _fadeDuration.inSeconds,
      'tick_ms': _tickIntervalMs,
      'retire_mode': _retireMode.name,
      'stop_fg_on_pause': stopForegroundOnPause,
    });

    _memoryTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_isAnyPlaying()) {
        unawaited(_sampleRuntimeSnapshot('periodic_60s'));
      }
    });

    _initialized = true;
    _lastEventNote = 'Ready (${_localFilePaths.length} fixtures staged)';
    await _sampleRuntimeSnapshot('init');
    _emit();
  }

  Future<void> _materializeFixtures() async {
    final dir = await getApplicationSupportDirectory();
    final fixtureDir = Directory('${dir.path}/poc_fixtures');
    if (!await fixtureDir.exists()) {
      await fixtureDir.create(recursive: true);
    }

    for (final track in tracks) {
      if (track.isMissing) {
        // Deliberately point at a non-existent file to exercise missing-file error handling.
        continue;
      }
      final outFile = File('${fixtureDir.path}/${track.fileName}');
      if (!await outFile.exists()) {
        final data = await rootBundle.load(track.assetPath);
        await outFile.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _localFilePaths[track.id] = outFile.path;
    }
  }

  Future<void> _configureAudioSession() async {
    _session = await AudioSession.instance;
    await _session!.configure(const AudioSessionConfiguration.music());

    _subs.add(
      _session!.interruptionEventStream.listen((event) {
        unawaited(_handleInterruption(event));
      }),
    );
    _subs.add(
      _session!.becomingNoisyEventStream.listen((_) {
        unawaited(_handleBecomingNoisy());
      }),
    );
  }

  void _attachDeckListeners(DeckId id, AudioPlayer player) {
    _subs.add(
      player.errorStream.listen((PlayerException error) {
        _errorCount++;
        final msg = _summarizeError(error);
        _setErrorFor(id, msg);
        logger.log('deck_error', {
          'deck': id.name,
          'track_id': _trackFor(id)?.id,
          'code': error.code,
          'error': msg,
        });
        _lastEventNote = 'Deck ${id.name.toUpperCase()} error: $msg';
        _emit();
      }),
    );

    _subs.add(
      player.playerStateStream.listen((state) {
        if (id == _activeDeck && state.processingState == ProcessingState.completed) {
          unawaited(_handleActiveTrackCompleted(id));
        }
        logger.log('deck_state', {
          'deck': id.name,
          'playing': state.playing,
          'processing': state.processingState.name,
          'track_id': _trackFor(id)?.id,
          'vol': _round3(player.volume),
        });
        _emit();
      }),
    );

    _subs.add(
      player.positionStream.listen((pos) {
        if (id == _activeDeck && !_isGaplessLoaded) {
          _maybeTriggerCueOrFade(pos);
        }
        _emit();
      }),
    );

    _subs.add(
      player.currentIndexStream.listen((idx) {
        if (id == _activeDeck && _isGaplessLoaded) {
          applyGaplessIndexChange(id, idx);
        }
      }),
    );
  }

  /// Applies a gapless track-index advance and immediately emits a fresh
  /// [EngineSnapshot] right after [onMediaItemChanged] so `MediaItem` and
  /// `PlaybackState` metadata remain synchronized without stale publications.
  bool applyGaplessIndexChange(DeckId id, int? playableIndex) {
    if (playableIndex == null) return false;
    final playable = _playableTracks();
    if (playableIndex < 0 || playableIndex >= playable.length) return false;

    final track = playable[playableIndex];
    final globalIdx = tracks.indexWhere((t) => t.id == track.id);
    if (globalIdx < 0 || globalIdx == _currentTrackIndex) return false;

    _currentTrackIndex = globalIdx;
    _setTrackFor(id, track);
    _transitionsCompleted++;
    onMediaItemChanged(track, _currentTrackIndex);
    logger.log('gapless_index_advance', {
      'track_id': track.id,
      'transitions': _transitionsCompleted,
    });
    _emit();
    return true;
  }

  void updateAppLifecycle(String state) {
    _appLifecycle = state;
    logger.log('activity_lifecycle', {'state': state});
    _emit();
  }

  Future<void> setFadeDuration(Duration duration) async {
    if (_fadeDuration == duration) return;
    _fadeDuration = duration;
    _lastEventNote = 'Crossfade set to ${duration.inSeconds}s';
    logger.log('config_change', {'fade_s': duration.inSeconds});

    if (_mode == EngineMode.crossfading) {
      _cancelFadeAndKeepSurvivingDeck('fade_duration_changed');
    }

    // Switch between 0s gapless setAudioSources() and dual-deck crossfade cleanly.
    if (duration == Duration.zero && _isAnyPlaying()) {
      await _startGaplessAt(_currentTrackIndex);
    } else if (duration > Duration.zero && _isGaplessLoaded && _isAnyPlaying()) {
      final pos = _activePlayer.position;
      await _playTrackSingleDeck(_currentTrackIndex, startPosition: pos);
    }
    _emit();
  }

  void setTickIntervalMs(int ms) {
    _tickIntervalMs = ms;
    logger.log('config_change', {'tick_ms': ms});
    _lastEventNote = 'Tick interval set to ${ms}ms';
    _emit();
  }

  void setRetireMode(RetireMode mode) {
    _retireMode = mode;
    logger.log('config_change', {'retire_mode': mode.name});
    _lastEventNote = 'Retire mode set to ${mode.name}';
    _emit();
  }

  void setAutoLoopSoak(bool enabled) {
    _autoLoopSoak = enabled;
    logger.log('config_change', {'auto_loop_soak': enabled});
    _emit();
  }

  Future<bool> _activateSession(String source) async {
    final session = _session;
    if (session == null) return false;
    logger.log('audio_session_activate_call', {
      'source': source,
      'app_lifecycle': _appLifecycle,
    });
    try {
      final granted = await session.setActive(true);
      _sessionActive = granted;
      logger.log('audio_session_activate_result', {
        'source': source,
        'granted': granted,
        'app_lifecycle': _appLifecycle,
      });
      return granted;
    } catch (e) {
      _sessionActive = false;
      logger.log('audio_session_activate_error', {
        'source': source,
        'error': _summarizeError(e),
        'app_lifecycle': _appLifecycle,
      });
      return false;
    }
  }

  Future<void> play({String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'play',
      'source': source,
      'command_gen': gen,
      'mode': _mode.name,
      'app_lifecycle': _appLifecycle,
    });

    // Never publish a fake `playing: true` to promote FGS before focus/playback.
    final granted = await _activateSession(source);
    if (!_genGuard.isCurrent(gen)) return;
    if (!granted) {
      _lastEventNote = 'Audio focus denied (lifecycle=$_appLifecycle)';
      _mode = EngineMode.paused;
      _emit();
      return;
    }

    if (_mode == EngineMode.idle || _mode == EngineMode.error) {
      if (_fadeDuration == Duration.zero) {
        await _startGaplessAt(_currentTrackIndex);
      } else {
        await _playTrackSingleDeck(_currentTrackIndex);
      }
      return;
    }

    if (_mode == EngineMode.crossfading || _mode == EngineMode.interruptedPaused) {
      if (_frozenFadeElapsedMs > 0 && _trackFor(_standbyDeck) != null) {
        await _resumeFrozenCrossfade(gen);
        return;
      }
    }

    await _activePlayer.setVolume(_duckFactor);
    if (!_genGuard.isCurrent(gen)) return;
    _mode = EngineMode.singlePlaying;
    unawaited(_activePlayer.play());
    _lastEventNote = 'Playing ${_trackFor(_activeDeck)?.format ?? ''}';
    await _sampleRuntimeSnapshot('after_play');
    _emit();
  }

  Future<void> pause({String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'pause',
      'source': source,
      'command_gen': gen,
      'mode': _mode.name,
    });
    _resumeAfterInterruption = false;
    _pauseFadeClockIfRunning();
    await Future.wait([_deckA.pause(), _deckB.pause()]);
    _mode = EngineMode.paused;
    _lastEventNote = 'Paused';
    _emit();
  }

  Future<void> stop({String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'stop',
      'source': source,
      'command_gen': gen,
    });
    _cancelFadeTimer();
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _cuedTrackIndex = null;
    _resumeAfterInterruption = false;
    await Future.wait([_deckA.stop(), _deckB.stop()]);
    await _session?.setActive(false);
    _sessionActive = false;
    _isGaplessLoaded = false;
    _mode = EngineMode.idle;
    _lastEventNote = 'Stopped';
    _emit();
  }

  Future<void> skipToNext({String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'next',
      'source': source,
      'command_gen': gen,
      'mode': _mode.name,
    });

    if (_fadeDuration == Duration.zero && _isGaplessLoaded) {
      if (_activePlayer.hasNext) {
        await _activePlayer.seekToNext();
      } else if (_autoLoopSoak) {
        await _startGaplessAt(0);
      }
      _emit();
      return;
    }

    final nextIdx = _findNextPlayableIndex(_currentTrackIndex, includeCurrentIfOnly: false);
    if (nextIdx == null) {
      _lastEventNote = 'End of queue';
      _emit();
      return;
    }

    final wasPlaying = _isAnyPlaying();
    _cancelFadeTimer();
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _cuedTrackIndex = null;

    if (!_genGuard.isCurrent(gen)) return;

    if (wasPlaying) {
      final granted = await _activateSession('next_$source');
      if (!_genGuard.isCurrent(gen) || !granted) return;
      await _startImmediateTrackOnStandbyAndSwap(nextIdx, gen);
    } else {
      await _loadTrackOnActive(nextIdx, gen, autoPlay: false);
    }
  }

  Future<void> skipToPrevious({String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'prev',
      'source': source,
      'command_gen': gen,
    });

    if (_activePlayer.position > const Duration(seconds: 3)) {
      await seek(Duration.zero, source: source);
      return;
    }

    final prevIdx = _findPrevPlayableIndex(_currentTrackIndex);
    _cancelFadeTimer();
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _cuedTrackIndex = null;

    if (!_genGuard.isCurrent(gen)) return;
    final wasPlaying = _isAnyPlaying();
    if (_fadeDuration == Duration.zero && _isGaplessLoaded && _activePlayer.hasPrevious) {
      await _activePlayer.seekToPrevious();
      _emit();
      return;
    }
    await _loadTrackOnActive(prevIdx, gen, autoPlay: wasPlaying);
  }

  Future<void> seek(Duration position, {String source = 'ui'}) async {
    final gen = _genGuard.next();
    logger.log('user_command', {
      'action': 'seek',
      'source': source,
      'command_gen': gen,
      'target_ms': position.inMilliseconds,
      'mode': _mode.name,
      'fade_t': _round3(_fadeProgress),
    });

    if (_mode == EngineMode.crossfading || _frozenFadeElapsedMs > 0) {
      _cancelFadeAndKeepSurvivingDeck('manual_seek');
      if (!_genGuard.isCurrent(gen)) return;
    }

    final dur = _activePlayer.duration ?? Duration.zero;
    final clamped = position < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && position > dur ? dur : position);
    await _activePlayer.seek(clamped);
    _lastEventNote = 'Seek to ${clamped.inSeconds}s';
    _emit();
  }

  Future<void> jumpToTrack(int index, {String source = 'ui'}) async {
    if (index < 0 || index >= tracks.length) return;
    final gen = _genGuard.next();
    final target = tracks[index];
    logger.log('user_command', {
      'action': 'jump_track',
      'source': source,
      'track_id': target.id,
      'command_gen': gen,
    });

    _cancelFadeTimer();
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _cuedTrackIndex = null;

    if (_fadeDuration == Duration.zero && target.isNormalPlayable) {
      await _startGaplessAt(index);
      return;
    }

    final granted = await _activateSession('jump_$source');
    if (!_genGuard.isCurrent(gen) || !granted) return;

    await _loadTrackOnActive(index, gen, autoPlay: true);
  }

  /// Fires 10 rapid Next commands within ~1.8 seconds to stress-test
  /// command-generation cancellation and ensure zero overlapping decks.
  Future<void> runRapidNextStressTest() async {
    logger.log('stress_rapid_next_start', {'count': 10});
    _lastEventNote = 'Running Rapid Next ×10 stress test...';
    _emit();
    for (var i = 0; i < 10; i++) {
      unawaited(skipToNext(source: 'stress_$i'));
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final bothPlaying = _deckA.playing && _deckB.playing;
    logger.log('stress_rapid_next_end', {
      'both_playing': bothPlaying,
      'active_deck': _activeDeck.name,
      'mode': _mode.name,
      'command_gen': _genGuard.current,
    });
    _lastEventNote = bothPlaying
        ? 'FAIL: Both decks playing after stress!'
        : 'Rapid Next ×10 done (active: Deck ${_activeDeck.name.toUpperCase()})';
    _emit();
  }

  Future<void> _startGaplessAt(int globalIndex) async {
    final gen = _genGuard.current;
    final playable = _playableTracks();
    if (playable.isEmpty) return;

    final startTrack = tracks[globalIndex].isNormalPlayable
        ? tracks[globalIndex]
        : playable.first;
    final initialPlayableIndex = playable.indexWhere((t) => t.id == startTrack.id);

    _cancelFadeTimer();
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _cuedTrackIndex = null;
    await _retirePlayer(_standbyPlayer, _standbyDeck);

    // Explicitly uses AudioPlayer.setAudioSources() (NOT deprecated ConcatenatingAudioSource).
    final sources = playable
        .map((t) => AudioSource.file(_localFilePaths[t.id]!))
        .toList();

    try {
      await _activePlayer.setAudioSources(
        sources,
        initialIndex: initialPlayableIndex >= 0 ? initialPlayableIndex : 0,
        preload: true,
      );
      if (!_genGuard.isCurrent(gen)) return;
      _isGaplessLoaded = true;
      _currentTrackIndex = tracks.indexWhere((t) => t.id == startTrack.id);
      _setTrackFor(_activeDeck, startTrack);
      _setErrorFor(_activeDeck, null);
      await _activePlayer.setLoopMode(_autoLoopSoak ? LoopMode.all : LoopMode.off);
      await _activePlayer.setVolume(_duckFactor);
      _mode = EngineMode.singlePlaying;
      onMediaItemChanged(startTrack, _currentTrackIndex);
      logger.log('gapless_sources_loaded', {
        'count': sources.length,
        'initial_track': startTrack.id,
      });
      unawaited(_activePlayer.play());
      _lastEventNote = 'Gapless (0s): ${startTrack.format}';
    } catch (e) {
      _errorCount++;
      final msg = _summarizeError(e);
      _setErrorFor(_activeDeck, msg);
      logger.log('gapless_load_error', {'error': msg});
      _mode = EngineMode.error;
      _lastEventNote = 'Gapless error: $msg';
    }
    _emit();
  }

  Future<void> _playTrackSingleDeck(
    int index, {
    Duration startPosition = Duration.zero,
  }) async {
    final gen = _genGuard.current;
    _isGaplessLoaded = false;
    await _activePlayer.setLoopMode(LoopMode.off);
    await _loadTrackOnActive(index, gen, autoPlay: true, startPosition: startPosition);
  }

  Future<void> _loadTrackOnActive(
    int index,
    int gen, {
    required bool autoPlay,
    Duration startPosition = Duration.zero,
  }) async {
    _isGaplessLoaded = false;
    await _retirePlayer(_standbyPlayer, _standbyDeck);
    if (!_genGuard.isCurrent(gen)) return;

    final track = tracks[index];
    _currentTrackIndex = index;
    _setTrackFor(_activeDeck, track);
    _setErrorFor(_activeDeck, null);

    try {
      final path = _resolveTrackPath(track);
      await _activePlayer.setAudioSource(
        AudioSource.file(path),
        initialPosition: startPosition,
        preload: true,
      );
      if (!_genGuard.isCurrent(gen)) return;
      await _activePlayer.setVolume(_duckFactor);
      onMediaItemChanged(track, index);

      if (autoPlay) {
        _mode = EngineMode.singlePlaying;
        unawaited(_activePlayer.play());
        _lastEventNote = 'Playing ${track.format} on Deck ${_activeDeck.name.toUpperCase()}';
        await _sampleRuntimeSnapshot('track_start');
      } else {
        _mode = EngineMode.paused;
        _lastEventNote = 'Loaded ${track.format} (paused)';
      }
    } catch (e) {
      _errorCount++;
      final msg = _summarizeError(e);
      _setErrorFor(_activeDeck, msg);
      logger.log('active_load_error', {
        'deck': _activeDeck.name,
        'track_id': track.id,
        'error': msg,
      });
      _mode = EngineMode.degradedFallback;
      _lastEventNote = 'Error on ${track.format}: $msg → skipping';
      _emit();

      // Recover cleanly to the next playable track.
      final fallbackIdx = _findNextPlayableIndex(index, includeCurrentIfOnly: false);
      if (fallbackIdx != null && fallbackIdx != index && _genGuard.isCurrent(gen)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!_genGuard.isCurrent(gen)) return;
        await _loadTrackOnActive(fallbackIdx, gen, autoPlay: autoPlay);
      } else {
        _mode = EngineMode.error;
      }
    }
    _emit();
  }

  /// Smooth immediate handoff for manual Next while playing (avoids silence gap
  /// when cancelling an older transition during rapid Next spam).
  Future<void> _startImmediateTrackOnStandbyAndSwap(int nextIdx, int gen) async {
    final targetTrack = tracks[nextIdx];
    final standby = _standbyPlayer;
    final standbyId = _standbyDeck;
    final outgoing = _activePlayer;
    final outgoingId = _activeDeck;

    try {
      final path = _resolveTrackPath(targetTrack);
      _setTrackFor(standbyId, targetTrack);
      _setErrorFor(standbyId, null);
      await standby.setAudioSource(AudioSource.file(path), preload: true);
      if (!_genGuard.isCurrent(gen)) return;

      await standby.setVolume(_duckFactor);
      unawaited(standby.play());
      await _retirePlayer(outgoing, outgoingId);
      if (!_genGuard.isCurrent(gen)) return;

      _activeDeck = standbyId;
      _currentTrackIndex = nextIdx;
      _isGaplessLoaded = false;
      _mode = EngineMode.singlePlaying;
      onMediaItemChanged(targetTrack, nextIdx);
      _lastEventNote = 'Switched → ${targetTrack.format} (Deck ${_activeDeck.name.toUpperCase()})';
    } catch (e) {
      _errorCount++;
      final msg = _summarizeError(e);
      _setErrorFor(standbyId, msg);
      logger.log('next_handoff_error', {
        'track_id': targetTrack.id,
        'error': msg,
      });
      final fallback = _findNextPlayableIndex(nextIdx, includeCurrentIfOnly: false);
      if (fallback != null && fallback != nextIdx && _genGuard.isCurrent(gen)) {
        await _startImmediateTrackOnStandbyAndSwap(fallback, gen);
      } else {
        _mode = EngineMode.degradedFallback;
        _lastEventNote = 'Next failed: $msg (keeping current deck)';
      }
    }
    _emit();
  }

  void _maybeTriggerCueOrFade(Duration position) {
    if (_fadeDuration <= Duration.zero) return;
    if (_mode != EngineMode.singlePlaying && _mode != EngineMode.cuingNext) {
      return;
    }
    final duration = _activePlayer.duration;
    if (duration == null || duration <= Duration.zero) return;

    final effectiveFade = CrossfadeMath.effectiveFadeDuration(
      trackDuration: duration,
      configuredFade: _fadeDuration,
    );
    final leadTime = CrossfadeMath.cueLeadTime(
      trackDuration: duration,
      effectiveFade: effectiveFade,
    );
    final remaining = duration - position;

    if (_mode == EngineMode.singlePlaying && remaining <= leadTime) {
      final nextIdx = _findNextPlayableIndex(_currentTrackIndex, includeCurrentIfOnly: _autoLoopSoak);
      if (nextIdx != null) {
        unawaited(_cueStandbyDeck(nextIdx, _genGuard.current));
      }
    } else if (_mode == EngineMode.cuingNext && remaining <= effectiveFade) {
      if (_standbyPlayer.processingState == ProcessingState.ready && _cuedTrackIndex != null) {
        _beginCrossfade(effectiveFade, _genGuard.current);
      } else if (remaining <= const Duration(milliseconds: 300)) {
        logger.log('cue_timeout', {
          'standby_deck': _standbyDeck.name,
          'standby_state': _standbyPlayer.processingState.name,
          'remaining_ms': remaining.inMilliseconds,
        });
        _cuedTrackIndex = null;
        _mode = EngineMode.degradedFallback;
        _lastEventNote = 'Standby not ready — degraded fallback';
        _emit();
      }
    }
  }

  Future<void> _cueStandbyDeck(int nextIdx, int gen) async {
    final track = tracks[nextIdx];
    final standbyId = _standbyDeck;
    final cueSw = Stopwatch()..start();
    _mode = EngineMode.cuingNext;
    _cuedTrackIndex = nextIdx;
    _setTrackFor(standbyId, track);
    _setErrorFor(standbyId, null);
    logger.log('cue_event', {
      'phase': 'start',
      'standby_deck': standbyId.name,
      'track_id': track.id,
      'format': track.format,
    });
    _emit();

    try {
      final path = _resolveTrackPath(track);
      await _standbyPlayer.setVolume(0.0);
      await _standbyPlayer.setAudioSource(AudioSource.file(path), preload: true);
      if (!_genGuard.isCurrent(gen)) return;

      cueSw.stop();
      logger.log('cue_event', {
        'phase': 'ready',
        'standby_deck': standbyId.name,
        'track_id': track.id,
        'cue_latency_ms': cueSw.elapsedMilliseconds,
      });
      _lastEventNote = 'Cued ${track.format} (${cueSw.elapsedMilliseconds}ms)';
    } catch (e) {
      _errorCount++;
      final msg = _summarizeError(e);
      _setErrorFor(standbyId, msg);
      logger.log('cue_event', {
        'phase': 'error',
        'standby_deck': standbyId.name,
        'track_id': track.id,
        'error': msg,
      });
      _cuedTrackIndex = null;
      _mode = EngineMode.degradedFallback;
      _lastEventNote = 'Cue failed (${track.format}): fallback active';
    }
    _emit();
  }

  void _beginCrossfade(Duration effectiveFade, int gen) {
    if (effectiveFade <= Duration.zero || _cuedTrackIndex == null) return;
    _effectiveFade = effectiveFade;
    _frozenFadeElapsedMs = 0.0;
    _fadeProgress = 0.0;
    _mediaItemSwappedForFade = false;
    _mode = EngineMode.crossfading;

    final outgoing = _activePlayer;
    final incoming = _standbyPlayer;
    final incomingTrack = _trackFor(_standbyDeck);

    logger.log('fade_event', {
      'phase': 'start',
      'command_gen': gen,
      'from_deck': _activeDeck.name,
      'to_deck': _standbyDeck.name,
      'from_track': _trackFor(_activeDeck)?.id,
      'to_track': incomingTrack?.id,
      'fade_ms': effectiveFade.inMilliseconds,
      'tick_ms': _tickIntervalMs,
      'duck_factor': _duckFactor,
    });

    unawaited(incoming.setVolume(0.0));
    unawaited(incoming.play());
    unawaited(outgoing.setVolume(_duckFactor));

    _fadeStopwatch
      ..reset()
      ..start();
    _lastTickUs = 0;
    _startFadeTimer(gen);
    _lastEventNote = 'Crossfading → ${incomingTrack?.format ?? ''}';
    _emit();
  }

  void _startFadeTimer(int gen) {
    _fadeTimer?.cancel();
    _fadeTimer = Timer.periodic(Duration(milliseconds: _tickIntervalMs), (_) {
      if (!_genGuard.isCurrent(gen) || _mode != EngineMode.crossfading) {
        _fadeTimer?.cancel();
        return;
      }

      final nowUs = _fadeStopwatch.elapsedMicroseconds;
      final tickDeltaMs = (nowUs - _lastTickUs) / 1000.0;
      final jitterMs = _lastTickUs == 0 ? 0.0 : (tickDeltaMs - _tickIntervalMs).abs();
      if (_lastTickUs > 0) {
        _jitterSamplesMs.add(jitterMs);
        if (_jitterSamplesMs.length > 500) {
          _jitterSamplesMs.removeAt(0);
        }
      }
      _lastTickUs = nowUs;

      final elapsedMs = _frozenFadeElapsedMs + (nowUs / 1000.0);
      final t = (elapsedMs / _effectiveFade.inMilliseconds).clamp(0.0, 1.0);
      _fadeProgress = t;

      final gains = CrossfadeMath.equalPower(progress: t, duckFactor: _duckFactor);
      unawaited(_activePlayer.setVolume(gains.outgoing));
      unawaited(_standbyPlayer.setVolume(gains.incoming));

      // Log sampled ticks (start, every ~250ms, completion) to keep logs compact & informative.
      if (t == 1.0 || nowUs < _tickIntervalMs * 1500 || (nowUs ~/ 250000) != ((nowUs - (tickDeltaMs * 1000).round()) ~/ 250000)) {
        logger.log('fade_tick', {
          't': _round3(t),
          'gain_out': _round3(gains.outgoing),
          'gain_in': _round3(gains.incoming),
          'duck': _duckFactor,
          'tick_delta_ms': _round2(tickDeltaMs),
          'jitter_ms': _round2(jitterMs),
          'out_vol_read': _round3(_activePlayer.volume),
          'in_vol_read': _round3(_standbyPlayer.volume),
        });
      }

      // Atomic MediaItem swap once at t >= 0.5.
      if (!_mediaItemSwappedForFade && t >= 0.5 && _cuedTrackIndex != null) {
        _mediaItemSwappedForFade = true;
        final newTrack = _trackFor(_standbyDeck);
        if (newTrack != null) {
          onMediaItemChanged(newTrack, _cuedTrackIndex!);
          logger.log('media_item_swap', {
            't': _round3(t),
            'new_track_id': newTrack.id,
          });
        }
      }

      if (t >= 1.0) {
        unawaited(_completeCrossfade(gen));
      } else {
        _emit();
      }
    });
  }

  Future<void> _completeCrossfade(int gen) async {
    _cancelFadeTimer();
    if (!_genGuard.isCurrent(gen)) return;

    final outgoingPlayer = _activePlayer;
    final outgoingId = _activeDeck;
    final incomingId = _standbyDeck;
    final newIndex = _cuedTrackIndex ?? _currentTrackIndex;

    await _retirePlayer(outgoingPlayer, outgoingId);
    if (!_genGuard.isCurrent(gen)) return;

    _activeDeck = incomingId;
    _currentTrackIndex = newIndex;
    _cuedTrackIndex = null;
    _fadeProgress = 0.0;
    _frozenFadeElapsedMs = 0.0;
    _transitionsCompleted++;
    _mode = EngineMode.singlePlaying;

    await _activePlayer.setVolume(_duckFactor);
    logger.log('fade_event', {
      'phase': 'complete',
      'command_gen': gen,
      'transitions': _transitionsCompleted,
      'active_deck': _activeDeck.name,
      'track_id': _trackFor(_activeDeck)?.id,
      'jitter_p50_ms': _round2(CrossfadeMath.percentile(_jitterSamplesMs, 0.50)),
      'jitter_p95_ms': _round2(CrossfadeMath.percentile(_jitterSamplesMs, 0.95)),
      'jitter_max_ms': _round2(CrossfadeMath.percentile(_jitterSamplesMs, 1.00)),
    });
    _lastEventNote =
        'Transition #$_transitionsCompleted → ${_trackFor(_activeDeck)?.format ?? ''}';
    await _sampleRuntimeSnapshot('transition_$_transitionsCompleted');
    _emit();
  }

  Future<void> _resumeFrozenCrossfade(int gen) async {
    _mode = EngineMode.crossfading;
    final gains = CrossfadeMath.equalPower(
      progress: _fadeProgress,
      duckFactor: _duckFactor,
    );
    await _activePlayer.setVolume(gains.outgoing);
    await _standbyPlayer.setVolume(gains.incoming);
    if (!_genGuard.isCurrent(gen)) return;

    unawaited(_activePlayer.play());
    unawaited(_standbyPlayer.play());
    _fadeStopwatch
      ..reset()
      ..start();
    _lastTickUs = 0;
    _startFadeTimer(gen);
    logger.log('fade_event', {
      'phase': 'resume',
      't': _round3(_fadeProgress),
    });
    _emit();
  }

  void _pauseFadeClockIfRunning() {
    if (_mode == EngineMode.crossfading) {
      _fadeTimer?.cancel();
      _fadeStopwatch.stop();
      _frozenFadeElapsedMs += _fadeStopwatch.elapsedMicroseconds / 1000.0;
    }
  }

  void _cancelFadeTimer() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _fadeStopwatch
      ..stop()
      ..reset();
    _lastTickUs = 0;
  }

  void _cancelFadeAndKeepSurvivingDeck(String reason) {
    final wasCrossfading = _mode == EngineMode.crossfading || _frozenFadeElapsedMs > 0;
    _cancelFadeTimer();
    if (!wasCrossfading) return;

    final keepIncoming = _fadeProgress >= 0.5 && _cuedTrackIndex != null;
    final outgoingPlayer = _activePlayer;
    final outgoingId = _activeDeck;
    final incomingId = _standbyDeck;

    if (keepIncoming) {
      unawaited(_retirePlayer(outgoingPlayer, outgoingId));
      _activeDeck = incomingId;
      _currentTrackIndex = _cuedTrackIndex!;
      final track = _trackFor(_activeDeck);
      if (track != null) onMediaItemChanged(track, _currentTrackIndex);
    } else {
      unawaited(_retirePlayer(_standbyPlayer, incomingId));
    }

    unawaited(_activePlayer.setVolume(_duckFactor));
    _cuedTrackIndex = null;
    _fadeProgress = 0.0;
    _frozenFadeElapsedMs = 0.0;
    _mode = _activePlayer.playing ? EngineMode.singlePlaying : EngineMode.paused;
    logger.log('fade_event', {
      'phase': 'cancel',
      'reason': reason,
      'kept': keepIncoming ? 'incoming' : 'outgoing',
      'active_deck': _activeDeck.name,
    });
  }

  Future<void> _retirePlayer(AudioPlayer player, DeckId id) async {
    try {
      if (_retireMode == RetireMode.stop) {
        await player.stop();
      } else {
        await player.pause();
        await player.seek(Duration.zero);
      }
      await player.setVolume(0.0);
    } catch (e) {
      logger.log('retire_error', {'deck': id.name, 'error': _summarizeError(e)});
    }
  }

  Future<void> _handleActiveTrackCompleted(DeckId id) async {
    if (_mode == EngineMode.crossfading) return;
    if (_isGaplessLoaded) return;

    logger.log('track_completed', {
      'deck': id.name,
      'track_id': _trackFor(id)?.id,
      'mode': _mode.name,
    });

    final nextIdx = _findNextPlayableIndex(_currentTrackIndex, includeCurrentIfOnly: _autoLoopSoak);
    if (nextIdx != null) {
      await _loadTrackOnActive(nextIdx, _genGuard.next(), autoPlay: true);
    } else {
      _mode = EngineMode.paused;
      _lastEventNote = 'Queue completed';
      _emit();
    }
  }

  Future<void> _handleInterruption(AudioInterruptionEvent event) async {
    logger.log('interruption', {
      'begin': event.begin,
      'type': event.type.name,
      'mode': _mode.name,
      'fade_t': _round3(_fadeProgress),
    });

    if (event.begin) {
      if (event.type == AudioInterruptionType.duck) {
        _duckFactor = 0.25;
        await _applyDuckingPreservingRelativeGain();
        _lastEventNote = 'Ducking active (0.25× relative)';
      } else {
        _resumeAfterInterruption = _isAnyPlaying() && event.type == AudioInterruptionType.pause;
        _pauseFadeClockIfRunning();
        await Future.wait([_deckA.pause(), _deckB.pause()]);
        _mode = EngineMode.interruptedPaused;
        _lastEventNote = 'Interrupted (${event.type.name}) — both decks paused';
      }
    } else {
      if (event.type == AudioInterruptionType.duck) {
        _duckFactor = 1.0;
        await _applyDuckingPreservingRelativeGain();
        _lastEventNote = 'Ducking ended (1.0×)';
      } else if (_resumeAfterInterruption && _mode == EngineMode.interruptedPaused) {
        _resumeAfterInterruption = false;
        await play(source: 'interruption_end');
        return;
      }
    }
    _emit();
  }

  Future<void> _applyDuckingPreservingRelativeGain() async {
    if (_mode == EngineMode.crossfading || _frozenFadeElapsedMs > 0) {
      final gains = CrossfadeMath.equalPower(
        progress: _fadeProgress,
        duckFactor: _duckFactor,
      );
      await Future.wait([
        _activePlayer.setVolume(gains.outgoing),
        _standbyPlayer.setVolume(gains.incoming),
      ]);
    } else {
      await _activePlayer.setVolume(_duckFactor);
    }
  }

  Future<void> _handleBecomingNoisy() async {
    final sw = Stopwatch()..start();
    _resumeAfterInterruption = false;
    final wasCrossfading = _mode == EngineMode.crossfading || _frozenFadeElapsedMs > 0;
    _cancelFadeAndKeepSurvivingDeck('becoming_noisy');
    await Future.wait([_deckA.pause(), _deckB.pause()]);
    sw.stop();
    _mode = EngineMode.paused;
    logger.log('becoming_noisy', {
      'pause_latency_ms': sw.elapsedMilliseconds,
      'was_crossfading': wasCrossfading,
      'active_deck': _activeDeck.name,
    });
    _lastEventNote = 'BT/Audio becoming noisy — paused (${sw.elapsedMilliseconds}ms)';
    _emit();
  }

  Future<Map<String, Object?>> _readDeviceInfo() async {
    try {
      final res = await _diagChannel.invokeMapMethod<String, Object?>('getDeviceInfo');
      return res ?? {};
    } catch (e) {
      return {'device_info_error': _summarizeError(e)};
    }
  }

  Future<void> _sampleRuntimeSnapshot(String reason) async {
    try {
      final res = await _diagChannel.invokeMapMethod<String, Object?>('getRuntimeSnapshot');
      if (res != null) {
        final totalPssKb = (res['totalPssKb'] as num?)?.toDouble() ?? 0.0;
        _nativePssMb = totalPssKb / 1024.0;
        _audioServiceForeground = (res['audioServiceForeground'] as bool?) ?? false;
        logger.log('runtime_snapshot', {'reason': reason, ...res});
      }
    } catch (e) {
      logger.log('runtime_snapshot_error', {
        'reason': reason,
        'error': _summarizeError(e),
      });
    }
  }

  String _resolveTrackPath(PocTrack track) {
    final path = _localFilePaths[track.id];
    if (path == null) {
      throw FileSystemException('Missing test fixture', track.fileName);
    }
    return path;
  }

  List<PocTrack> _playableTracks() =>
      tracks.where((t) => t.isNormalPlayable).toList();

  int? _findNextPlayableIndex(int fromIndex, {required bool includeCurrentIfOnly}) {
    for (var offset = 1; offset <= tracks.length; offset++) {
      final idx = (fromIndex + offset) % tracks.length;
      if (!_autoLoopSoak && idx < fromIndex) return null;
      if (tracks[idx].isNormalPlayable) {
        if (!includeCurrentIfOnly && idx == fromIndex) return null;
        return idx;
      }
    }
    return null;
  }

  int _findPrevPlayableIndex(int fromIndex) {
    for (var offset = 1; offset <= tracks.length; offset++) {
      final idx = (fromIndex - offset + tracks.length) % tracks.length;
      if (tracks[idx].isNormalPlayable) return idx;
    }
    return fromIndex;
  }

  bool _isAnyPlaying() => _deckA.playing || _deckB.playing;

  String _summarizeError(Object error) {
    final s = error.toString();
    return s.length > 140 ? '${s.substring(0, 140)}...' : s;
  }

  double _round2(double v) => (v * 100).round() / 100.0;
  double _round3(double v) => (v * 1000).round() / 1000.0;

  EngineSnapshot snapshot() {
    final snapA = DeckSnapshot(
      id: DeckId.a,
      track: _deckATrack,
      processingState: _deckA.processingState,
      playing: _deckA.playing,
      position: _deckA.position,
      duration: _deckA.duration ?? Duration.zero,
      volume: _deckA.volume,
      lastError: _deckAError,
    );
    final snapB = DeckSnapshot(
      id: DeckId.b,
      track: _deckBTrack,
      processingState: _deckB.processingState,
      playing: _deckB.playing,
      position: _deckB.position,
      duration: _deckB.duration ?? Duration.zero,
      volume: _deckB.volume,
      lastError: _deckBError,
    );
    final audibleIsIncoming =
        (_mode == EngineMode.crossfading || _frozenFadeElapsedMs > 0) &&
            _fadeProgress >= 0.5 &&
            _cuedTrackIndex != null;
    final audibleDeck = audibleIsIncoming
        ? (_activeDeck == DeckId.a ? snapB : snapA)
        : (_activeDeck == DeckId.a ? snapA : snapB);

    return EngineSnapshot(
      mode: _mode,
      activeDeck: _activeDeck,
      deckA: snapA,
      deckB: snapB,
      currentTrackIndex: audibleIsIncoming ? _cuedTrackIndex! : _currentTrackIndex,
      currentTrack: audibleDeck.track ?? tracks[_currentTrackIndex],
      fadeDuration: _fadeDuration,
      tickIntervalMs: _tickIntervalMs,
      retireMode: _retireMode,
      fadeProgress: _fadeProgress,
      duckFactor: _duckFactor,
      commandGeneration: _genGuard.current,
      transitionsCompleted: _transitionsCompleted,
      errorCount: _errorCount,
      jitterP50Ms: CrossfadeMath.percentile(_jitterSamplesMs, 0.50),
      jitterP95Ms: CrossfadeMath.percentile(_jitterSamplesMs, 0.95),
      jitterMaxMs: CrossfadeMath.percentile(_jitterSamplesMs, 1.00),
      autoLoopSoak: _autoLoopSoak,
      lastEventNote: _lastEventNote,
      appLifecycle: _appLifecycle,
      sessionActive: _sessionActive,
      nativePssMb: _nativePssMb,
      audioServiceForeground: _audioServiceForeground,
      isPlayingAudible: _isAnyPlaying(),
      audiblePosition: audibleDeck.position,
      audibleDuration: audibleDeck.duration,
      processingState: audibleDeck.processingState,
    );
  }

  void _emit() {
    if (!_initialized) return;
    onStateChanged(snapshot());
  }

  Future<void> flushLogs() async {
    await _sampleRuntimeSnapshot('manual_flush');
    await logger.flush();
  }

  Future<void> dispose() async {
    _cancelFadeTimer();
    _memoryTimer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    await _deckA.dispose();
    await _deckB.dispose();
  }
}
