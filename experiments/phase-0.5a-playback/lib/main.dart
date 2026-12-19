import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import 'logging/diagnostic_logger.dart';
import 'playback/poc_audio_handler.dart';
import 'ui/poc_screen.dart';

/// Toggle via `--dart-define=STOP_FG_ON_PAUSE=false` to empirically compare
/// Android 15+/17 background-resume FGS and audio-focus behavior.
const bool kStopForegroundOnPause = bool.fromEnvironment(
  'STOP_FG_ON_PAUSE',
  defaultValue: true,
);

/// Toggle via `--dart-define=ANDROID_APPLY_AUDIO_ATTRIBUTES=false` to compare
/// ExoPlayer `AudioTrack` attributes and audio-focus behavior against `true`.
/// Defaulted to `true` after Pixel 6a (Android 17) comparison confirmed
/// `CONTENT_TYPE_MUSIC` with zero duplicate `requestAudioFocus()` calls.
const bool kAndroidApplyAudioAttributes = bool.fromEnvironment(
  'ANDROID_APPLY_AUDIO_ATTRIBUTES',
  defaultValue: true,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final logger = DiagnosticLogger();
  await logger.init();

  final handler = await AudioService.init<PocAudioHandler>(
    builder: () => PocAudioHandler(logger: logger),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'dev.skiddo.poc.playback',
      androidNotificationChannelName: 'Skiddo 0.5a Playback PoC',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: kStopForegroundOnPause,
    ),
  );

  await handler.initialize(
    stopForegroundOnPause: kStopForegroundOnPause,
    androidApplyAudioAttributes: kAndroidApplyAudioAttributes,
  );

  runApp(PocApp(handler: handler, logger: logger));
}

class PocApp extends StatefulWidget {
  const PocApp({
    super.key,
    required this.handler,
    required this.logger,
  });

  final PocAudioHandler handler;
  final DiagnosticLogger logger;

  @override
  State<PocApp> createState() => _PocAppState();
}

class _PocAppState extends State<PocApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.handler.engine.updateAppLifecycle(state.name);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skiddo 0.5a Playback PoC',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: PocScreen(
        handler: widget.handler,
        logger: widget.logger,
        stopForegroundOnPause: kStopForegroundOnPause,
      ),
    );
  }
}
