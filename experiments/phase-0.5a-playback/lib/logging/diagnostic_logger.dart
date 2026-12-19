import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Zero-PII structured JSONL logger with monotonic microsecond timestamps.
/// Writes to app-specific storage so logs can be retrieved via `adb pull`.
class DiagnosticLogger extends ChangeNotifier {
  DiagnosticLogger({int maxUiLines = 120}) : _maxUiLines = maxUiLines;

  final int _maxUiLines;
  final Stopwatch _stopwatch = Stopwatch()..start();
  final Queue<String> _recentLines = Queue<String>();

  IOSink? _sink;
  File? _logFile;
  int _eventCount = 0;
  bool _initialized = false;

  String? get logFilePath => _logFile?.path;
  int get eventCount => _eventCount;
  List<String> get recentLines => List<String>.unmodifiable(_recentLines);

  Future<void> init() async {
    if (_initialized) return;
    final dir = await getApplicationSupportDirectory();
    final logDir = Directory('${dir.path}/poc_logs');
    if (!await logDir.exists()) {
      await logDir.create(recursive: true);
    }
    final ts = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    _logFile = File('${logDir.path}/poc_$ts.jsonl');
    _sink = _logFile!.openWrite(mode: FileMode.writeOnlyAppend);
    _initialized = true;
    log('logger_init', {'format': 'jsonl'});
  }

  void log(String event, [Map<String, Object?> fields = const {}]) {
    final nowUtcMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final monoUs = _stopwatch.elapsedMicroseconds;
    final payload = <String, Object?>{
      'mono_us': monoUs,
      'utc_ms': nowUtcMs,
      'event': event,
      ...fields,
    };
    final line = jsonEncode(payload);
    _eventCount++;

    _sink?.writeln(line);
    if (kDebugMode) {
      debugPrint('[POC] $line');
    }

    final short =
        '${(monoUs / 1000000.0).toStringAsFixed(3)}s $event ${fields.isEmpty ? '' : jsonEncode(fields)}';
    _recentLines.addFirst(short);
    while (_recentLines.length > _maxUiLines) {
      _recentLines.removeLast();
    }
    notifyListeners();
  }

  Future<void> flush() async {
    await _sink?.flush();
  }

  @override
  void dispose() {
    _sink?.close();
    super.dispose();
  }
}
