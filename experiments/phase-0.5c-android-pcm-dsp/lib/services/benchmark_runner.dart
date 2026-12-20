import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../dsp/dsp_pipeline.dart';

Future<Map<String, Object?>> _runFullDspIsolate({
  required String path,
  required int sampleRateHz,
  required int channels,
  required int chunkFrames,
  required bool includeSpectral,
}) {
  return Isolate.run(() {
    final res = DspPipeline.analyzePcmFloat32File(
      path: path,
      sampleRateHz: sampleRateHz,
      channels: channels,
      chunkFrames: chunkFrames,
      includeSpectral: includeSpectral,
    );
    return res.toJson();
  });
}

Future<Map<String, Object?>> _runCoreLufsIsolate({
  required String path,
  required int sampleRateHz,
  required int channels,
  required int chunkFrames,
}) {
  return Isolate.run(
    () => DspPipeline.benchmarkCoreLufsOnFloat32File(
      path: path,
      sampleRateHz: sampleRateHz,
      channels: channels,
      chunkFrames: chunkFrames,
    ),
  );
}

/// Orchestrates the Phase 0.5c Android PCM decode + DSP + loudness benchmark.
///
/// Writes raw JSONL (`phase_05c_raw.jsonl`) and CSV summary
/// (`phase_05c_summary.csv`) to the app-private `resultsDir`.
class BenchmarkRunner {
  static const MethodChannel _channel = MethodChannel('dev.skiddo.poc/pcm_dsp');

  Future<Map<String, Object?>> getEnvironment() async {
    final res = await _channel.invokeMapMethod<String, Object?>(
      'getEnvironment',
    );
    return res ?? <String, Object?>{};
  }

  Future<Map<String, Object?>> _memorySnapshot() async {
    final res = await _channel.invokeMapMethod<String, Object?>(
      'getMemorySnapshot',
    );
    return res ?? <String, Object?>{};
  }

  Future<Map<String, Object?>> _decodeFile({
    required String filePath,
    required String mode,
    int chunkFrames = 16384,
    int targetSampleRateHz = 22050,
    int timeoutMs = 60000,
    bool computeNativeDsp = true,
    int simulateCancelAfterMs = 0,
    bool preserveChannels = true,
  }) async {
    final res = await _channel.invokeMapMethod<String, Object?>('decodeFile', {
      'filePath': filePath,
      'mode': mode,
      'chunkFrames': chunkFrames,
      'targetSampleRateHz': targetSampleRateHz,
      'timeoutMs': timeoutMs,
      'computeNativeDsp': computeNativeDsp,
      'simulateCancelAfterMs': simulateCancelAfterMs,
      'preserveChannels': preserveChannels,
    });
    return res ?? <String, Object?>{'ok': false, 'error': 'null result'};
  }

  Future<Map<String, Object?>> _nativeLufsOnPcm({
    required String pcmPath,
    required int sampleRateHz,
    required int channels,
    required int chunkFrames,
  }) async {
    final res = await _channel
        .invokeMapMethod<String, Object?>('benchmarkNativeLufsOnPcmFile', {
          'pcmPath': pcmPath,
          'sampleRateHz': sampleRateHz,
          'channels': channels,
          'chunkFrames': chunkFrames,
        });
    return res ?? <String, Object?>{'ok': false, 'error': 'null result'};
  }

  Future<bool> _deleteTempFile(String path) async {
    final res = await _channel.invokeMethod<bool>('deleteTempFile', {
      'path': path,
    });
    return res ?? false;
  }

  Future<int> _cleanupTempCache() async {
    final res = await _channel.invokeMethod<int>('cleanupTempCache');
    return res ?? 0;
  }

  /// Runs the full Phase 0.5c suite and returns summary metadata.
  Future<Map<String, Object?>> runFullSuite({
    required void Function(String line) onLog,
  }) async {
    final env = await getEnvironment();
    final fixturesDir = env['fixturesDir'] as String? ?? '';
    final resultsDir = env['resultsDir'] as String? ?? '';
    if (fixturesDir.isEmpty || resultsDir.isEmpty) {
      throw StateError('Missing fixturesDir or resultsDir from native env.');
    }

    final manifestFile = File('$fixturesDir/manifest.json');
    if (!manifestFile.existsSync()) {
      throw StateError('Missing fixtures/manifest.json at $fixturesDir');
    }
    final manifest =
        jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
    final files = (manifest['files'] as List<Object?>)
        .cast<Map<String, Object?>>();

    await Directory(resultsDir).create(recursive: true);
    final jsonlFile = File('$resultsDir/phase_05c_raw.jsonl');
    final csvFile = File('$resultsDir/phase_05c_summary.csv');
    final jsonlSink = jsonlFile.openWrite(mode: FileMode.write);
    final csvRows = <String>[
      [
        'section',
        'fixture',
        'run_type',
        'iteration',
        'mode',
        'chunk_frames',
        'ok',
        'mime_type',
        'codec_name',
        'sample_rate_hz',
        'channels',
        'pcm_encoding',
        'bit_depth',
        'decoded_duration_ms',
        'decode_wall_ms',
        'dsp_or_write_wall_ms',
        'dart_dsp_ms',
        'end_to_end_ms',
        'rtf_decode',
        'rtf_e2e',
        'cpu_time_ms',
        'peak_total_pss_kb',
        'native_lufs',
        'dart_lufs',
        'sample_peak_db',
        'rms_db',
        'bpm',
        'bpm_conf',
        'hook_start_ms',
        'hook_end_ms',
        'blob_raw_bytes',
        'blob_gzip_bytes',
        'error',
      ].join(','),
    ];

    void emitEvent(Map<String, Object?> event) {
      jsonlSink.writeln(jsonEncode(event));
    }

    void emitCsvRow({
      required String section,
      required String fixture,
      required String runType,
      required int iteration,
      required String mode,
      required int chunkFrames,
      required bool ok,
      Object? mimeType = '',
      Object? codecName = '',
      Object? sampleRateHz = '',
      Object? channels = '',
      Object? pcmEncoding = '',
      Object? bitDepth = '',
      Object? decodedDurationMs = '',
      Object? decodeWallMs = '',
      Object? dspOrWriteWallMs = '',
      Object? dartDspMs = '',
      Object? endToEndMs = '',
      Object? rtfDecode = '',
      Object? rtfE2e = '',
      Object? cpuTimeMs = '',
      Object? peakTotalPssKb = '',
      Object? nativeLufs = '',
      Object? dartLufs = '',
      Object? samplePeakDb = '',
      Object? rmsDb = '',
      Object? bpm = '',
      Object? bpmConf = '',
      Object? hookStartMs = '',
      Object? hookEndMs = '',
      Object? blobRawBytes = '',
      Object? blobGzipBytes = '',
      Object? error = '',
    }) {
      String esc(Object? v) {
        final s = v == null ? '' : v.toString();
        if (s.contains(',') || s.contains('"') || s.contains('\n')) {
          return '"${s.replaceAll('"', '""')}"';
        }
        return s;
      }

      csvRows.add(
        [
          section,
          fixture,
          runType,
          iteration,
          mode,
          chunkFrames,
          ok,
          mimeType,
          codecName,
          sampleRateHz,
          channels,
          pcmEncoding,
          bitDepth,
          decodedDurationMs,
          decodeWallMs,
          dspOrWriteWallMs,
          dartDspMs,
          endToEndMs,
          rtfDecode,
          rtfE2e,
          cpuTimeMs,
          peakTotalPssKb,
          nativeLufs,
          dartLufs,
          samplePeakDb,
          rmsDb,
          bpm,
          bpmConf,
          hookStartMs,
          hookEndMs,
          blobRawBytes,
          blobGzipBytes,
          error,
        ].map(esc).join(','),
      );
    }

    String fmtNum(Object? v, [int digits = 2]) {
      if (v is num && v.isFinite) return v.toStringAsFixed(digits);
      return '';
    }

    final suiteSw = Stopwatch()..start();
    final cleanedBefore = await _cleanupTempCache();
    final startMem = await _memorySnapshot();

    emitEvent({
      'type': 'suite_start',
      'timestampUtc': DateTime.now().toUtc().toIso8601String(),
      'environment': env,
      'cleanedStaleTempFiles': cleanedBefore,
      'fixtureCount': files.length,
    });
    onLog('Suite started on ${env['model']} (API ${env['sdkInt']})');
    onLog('Fixtures: ${files.length} files at $fixturesDir');

    // Helper: run end-to-end Mode B (temp PCM -> Dart isolate DSP -> delete temp).
    Future<Map<String, Object?>> runEndToEndTempPcm({
      required String fixtureName,
      required String filePath,
      required int chunkFrames,
      required bool includeSpectral,
    }) async {
      final e2eSw = Stopwatch()..start();
      final dec = await _decodeFile(
        filePath: filePath,
        mode: 'temp_pcm_file',
        chunkFrames: chunkFrames,
        targetSampleRateHz: 22050,
        computeNativeDsp: true,
      );
      final okDec = dec['ok'] == true;
      final tempPath = dec['tempPcmPath'] as String?;
      final tempSr = (dec['tempPcmSampleRateHz'] as num?)?.toInt() ?? 22050;
      final tempCh = (dec['tempPcmChannels'] as num?)?.toInt() ?? 1;
      Map<String, Object?>? dartJson;
      var deletedTemp = true;

      if (okDec && tempPath != null && tempPath.isNotEmpty) {
        try {
          dartJson = await _runFullDspIsolate(
            path: tempPath,
            sampleRateHz: tempSr,
            channels: tempCh,
            chunkFrames: chunkFrames,
            includeSpectral: includeSpectral,
          );
        } finally {
          deletedTemp = await _deleteTempFile(tempPath);
        }
      }
      e2eSw.stop();
      return {
        'decode': dec,
        'dartDsp': dartJson,
        'endToEndMs': e2eSw.elapsedMicroseconds / 1000.0,
        'tempDeletedAfterDart': deletedTemp,
      };
    }

    // ------------------------------------------------------------------
    // Section 1: Sequential corpus sweep (all fixtures, Mode B + Mode A)
    // ------------------------------------------------------------------
    onLog('--- Section 1: Sequential Corpus Sweep (chunk=16384) ---');
    var corpusPass = 0;
    var corpusErrors = 0;
    for (final item in files) {
      final name = item['name'] as String;
      final category = item['category'] as String? ?? '';
      final fullPath = '$fixturesDir/$name';

      // Mode A: native streaming decode + NativeLufsMeter (zero temp I/O).
      final modeA = await _decodeFile(
        filePath: fullPath,
        mode: 'native_stream',
        chunkFrames: 16384,
        computeNativeDsp: true,
      );
      final okA = modeA['ok'] == true;
      final natDspA = modeA['nativeDsp'] as Map<Object?, Object?>?;
      emitEvent({
        'type': 'corpus_mode_a',
        'fixture': name,
        'category': category,
        'result': modeA,
      });
      emitCsvRow(
        section: 'corpus_native_stream',
        fixture: name,
        runType: 'sequential',
        iteration: 1,
        mode: 'native_stream',
        chunkFrames: 16384,
        ok: okA,
        mimeType: modeA['mimeType'],
        codecName: modeA['codecName'],
        sampleRateHz: modeA['sampleRateHz'],
        channels: modeA['channels'],
        pcmEncoding: modeA['pcmEncodingName'],
        bitDepth: modeA['bitDepth'],
        decodedDurationMs: fmtNum(modeA['decodedDurationMs']),
        decodeWallMs: fmtNum(modeA['decodeWallMs']),
        dspOrWriteWallMs: fmtNum(modeA['dspOrWriteWallMs']),
        endToEndMs: fmtNum(modeA['totalWallMs']),
        rtfDecode: fmtNum(modeA['rtfDecode']),
        rtfE2e: fmtNum(modeA['rtfTotal']),
        cpuTimeMs: modeA['cpuTimeMs'],
        peakTotalPssKb: modeA['peakTotalPssKb'],
        nativeLufs: fmtNum(natDspA?['lufs']),
        samplePeakDb: fmtNum(natDspA?['samplePeakDb']),
        rmsDb: fmtNum(natDspA?['rmsDb']),
        error: modeA['error'],
      );

      // Mode B: temp mono 22,050 Hz float32 PCM -> Dart isolate full DSP.
      if (okA) {
        final modeB = await runEndToEndTempPcm(
          fixtureName: name,
          filePath: fullPath,
          chunkFrames: 16384,
          includeSpectral: true,
        );
        final dec = modeB['decode'] as Map<String, Object?>;
        final dartDsp = modeB['dartDsp'] as Map<String, Object?>?;
        final e2eMs = modeB['endToEndMs'] as double;
        final decDurMs = (dec['decodedDurationMs'] as num?)?.toDouble() ?? 0.0;
        final dartTimings = dartDsp?['timingsMs'] as Map<String, Object?>?;
        final dartLufsMap = dartDsp?['lufs'] as Map<String, Object?>?;
        final tempoMap = dartDsp?['tempo'] as Map<String, Object?>?;
        final hooks = dartDsp?['hooks'] as List<Object?>?;
        final topHook = (hooks != null && hooks.isNotEmpty)
            ? hooks.first as Map<String, Object?>
            : null;
        final blobMap = dartDsp?['featureBlob'] as Map<String, Object?>?;
        final natDspB = dec['nativeDsp'] as Map<Object?, Object?>?;

        emitEvent({
          'type': 'corpus_mode_b',
          'fixture': name,
          'category': category,
          'result': modeB,
        });
        emitCsvRow(
          section: 'corpus_temp_pcm_dart',
          fixture: name,
          runType: 'sequential',
          iteration: 1,
          mode: 'temp_pcm_file',
          chunkFrames: 16384,
          ok: dec['ok'] == true && dartDsp != null,
          mimeType: dec['mimeType'],
          codecName: dec['codecName'],
          sampleRateHz: dec['sampleRateHz'],
          channels: dec['channels'],
          pcmEncoding: dec['pcmEncodingName'],
          bitDepth: dec['bitDepth'],
          decodedDurationMs: fmtNum(decDurMs),
          decodeWallMs: fmtNum(dec['decodeWallMs']),
          dspOrWriteWallMs: fmtNum(dec['dspOrWriteWallMs']),
          dartDspMs: fmtNum(dartTimings?['total']),
          endToEndMs: fmtNum(e2eMs),
          rtfDecode: fmtNum(dec['rtfDecode']),
          rtfE2e: fmtNum(e2eMs > 0 ? decDurMs / e2eMs : 0),
          cpuTimeMs: dec['cpuTimeMs'],
          peakTotalPssKb: dec['peakTotalPssKb'],
          nativeLufs: fmtNum(natDspB?['lufs']),
          dartLufs: fmtNum(dartLufsMap?['lufs']),
          samplePeakDb: fmtNum(natDspB?['samplePeakDb']),
          rmsDb: fmtNum(natDspB?['rmsDb']),
          bpm: fmtNum(tempoMap?['bpm']),
          bpmConf: fmtNum(tempoMap?['confidence'], 3),
          hookStartMs: topHook?['startMs'],
          hookEndMs: topHook?['endMs'],
          blobRawBytes: blobMap?['rawBytes'],
          blobGzipBytes: blobMap?['gzipBytes'],
          error: dec['error'],
        );
        corpusPass++;
        onLog(
          'OK $name | ${dec['mimeType']} ${dec['sampleRateHz']}Hz ${dec['channels']}ch '
          '${dec['pcmEncodingName']} | natLUFS=${fmtNum(natDspB?['lufs'], 1)} '
          'dartLUFS=${fmtNum(dartLufsMap?['lufs'], 1)} '
          'bpm=${fmtNum(tempoMap?['bpm'], 1)} '
          'e2e=${fmtNum(e2eMs, 0)}ms',
        );
      } else {
        corpusErrors++;
        onLog('ERR/EXPECTED $name | ${modeA['error']}');
      }
    }

    // ------------------------------------------------------------------
    // Section 2: Cold vs Warm runs (5 warm iterations for median & p95)
    // ------------------------------------------------------------------
    onLog('--- Section 2: Cold vs Warm Runs (60s MP3/M4A/FLAC, 240s MP3) ---');
    const warmTargets = <String>[
      'medium_60s_44k_stereo.mp3',
      'medium_60s_48k_stereo.m4a',
      'medium_60s_44k_stereo.flac',
      'long_240s_44k_stereo.mp3',
    ];
    final coldWarmSummary = <String, Object?>{};
    for (final name in warmTargets) {
      final path = '$fixturesDir/$name';
      if (!File(path).existsSync()) continue;
      final modeATimes = <double>[];
      final modeBE2eTimes = <double>[];
      final dartDspTimes = <double>[];
      for (var iter = 0; iter < 6; iter++) {
        final runType = iter == 0 ? 'cold' : 'warm';
        final a = await _decodeFile(
          filePath: path,
          mode: 'native_stream',
          chunkFrames: 16384,
          computeNativeDsp: true,
        );
        final aMs = (a['totalWallMs'] as num?)?.toDouble() ?? 0.0;
        if (iter > 0) modeATimes.add(aMs);
        emitEvent({
          'type': 'cold_warm_mode_a',
          'fixture': name,
          'runType': runType,
          'iteration': iter,
          'result': a,
        });
        emitCsvRow(
          section: 'cold_warm_native_stream',
          fixture: name,
          runType: runType,
          iteration: iter,
          mode: 'native_stream',
          chunkFrames: 16384,
          ok: a['ok'] == true,
          mimeType: a['mimeType'],
          codecName: a['codecName'],
          sampleRateHz: a['sampleRateHz'],
          channels: a['channels'],
          pcmEncoding: a['pcmEncodingName'],
          bitDepth: a['bitDepth'],
          decodedDurationMs: fmtNum(a['decodedDurationMs']),
          decodeWallMs: fmtNum(a['decodeWallMs']),
          dspOrWriteWallMs: fmtNum(a['dspOrWriteWallMs']),
          endToEndMs: fmtNum(aMs),
          rtfDecode: fmtNum(a['rtfDecode']),
          rtfE2e: fmtNum(a['rtfTotal']),
          cpuTimeMs: a['cpuTimeMs'],
          peakTotalPssKb: a['peakTotalPssKb'],
          error: a['error'],
        );

        final b = await runEndToEndTempPcm(
          fixtureName: name,
          filePath: path,
          chunkFrames: 16384,
          includeSpectral: true,
        );
        final dec = b['decode'] as Map<String, Object?>;
        final dartDsp = b['dartDsp'] as Map<String, Object?>?;
        final e2eMs = b['endToEndMs'] as double;
        final dartTimings = dartDsp?['timingsMs'] as Map<String, Object?>?;
        final dartMs = (dartTimings?['total'] as num?)?.toDouble() ?? 0.0;
        final decDurMs = (dec['decodedDurationMs'] as num?)?.toDouble() ?? 0.0;
        if (iter > 0) {
          modeBE2eTimes.add(e2eMs);
          dartDspTimes.add(dartMs);
        }
        emitEvent({
          'type': 'cold_warm_mode_b',
          'fixture': name,
          'runType': runType,
          'iteration': iter,
          'result': b,
        });
        emitCsvRow(
          section: 'cold_warm_temp_pcm_dart',
          fixture: name,
          runType: runType,
          iteration: iter,
          mode: 'temp_pcm_file',
          chunkFrames: 16384,
          ok: dec['ok'] == true && dartDsp != null,
          mimeType: dec['mimeType'],
          codecName: dec['codecName'],
          sampleRateHz: dec['sampleRateHz'],
          channels: dec['channels'],
          pcmEncoding: dec['pcmEncodingName'],
          bitDepth: dec['bitDepth'],
          decodedDurationMs: fmtNum(decDurMs),
          decodeWallMs: fmtNum(dec['decodeWallMs']),
          dspOrWriteWallMs: fmtNum(dec['dspOrWriteWallMs']),
          dartDspMs: fmtNum(dartMs),
          endToEndMs: fmtNum(e2eMs),
          rtfDecode: fmtNum(dec['rtfDecode']),
          rtfE2e: fmtNum(e2eMs > 0 ? decDurMs / e2eMs : 0),
          cpuTimeMs: dec['cpuTimeMs'],
          peakTotalPssKb: dec['peakTotalPssKb'],
          error: dec['error'],
        );
      }
      coldWarmSummary[name] = {
        'modeA_warm_median_ms': _percentile(modeATimes, 50),
        'modeA_warm_p95_ms': _percentile(modeATimes, 95),
        'modeB_e2e_warm_median_ms': _percentile(modeBE2eTimes, 50),
        'modeB_e2e_warm_p95_ms': _percentile(modeBE2eTimes, 95),
        'dart_dsp_warm_median_ms': _percentile(dartDspTimes, 50),
        'dart_dsp_warm_p95_ms': _percentile(dartDspTimes, 95),
      };
      onLog(
        'WARM $name | modeA_med=${fmtNum(_percentile(modeATimes, 50), 1)}ms '
        'modeB_e2e_med=${fmtNum(_percentile(modeBE2eTimes, 50), 1)}ms '
        'dartDSP_med=${fmtNum(_percentile(dartDspTimes, 50), 1)}ms',
      );
    }

    // ------------------------------------------------------------------
    // Section 3: Chunk-size sweep (4096, 16384, 65536) on 240s FLAC & MP3
    // ------------------------------------------------------------------
    onLog('--- Section 3: Chunk-Size Sweep (4096 / 16384 / 65536) ---');
    for (final name in <String>[
      'long_240s_44k_stereo.mp3',
      'long_240s_44k_stereo.flac',
    ]) {
      final path = '$fixturesDir/$name';
      if (!File(path).existsSync()) continue;
      for (final chunk in const <int>[4096, 16384, 65536]) {
        for (var iter = 1; iter <= 3; iter++) {
          final a = await _decodeFile(
            filePath: path,
            mode: 'native_stream',
            chunkFrames: chunk,
            computeNativeDsp: true,
          );
          emitEvent({
            'type': 'chunk_sweep',
            'fixture': name,
            'chunkFrames': chunk,
            'iteration': iter,
            'result': a,
          });
          emitCsvRow(
            section: 'chunk_sweep_native',
            fixture: name,
            runType: 'warm',
            iteration: iter,
            mode: 'native_stream',
            chunkFrames: chunk,
            ok: a['ok'] == true,
            mimeType: a['mimeType'],
            codecName: a['codecName'],
            sampleRateHz: a['sampleRateHz'],
            channels: a['channels'],
            pcmEncoding: a['pcmEncodingName'],
            bitDepth: a['bitDepth'],
            decodedDurationMs: fmtNum(a['decodedDurationMs']),
            decodeWallMs: fmtNum(a['decodeWallMs']),
            dspOrWriteWallMs: fmtNum(a['dspOrWriteWallMs']),
            endToEndMs: fmtNum(a['totalWallMs']),
            rtfDecode: fmtNum(a['rtfDecode']),
            rtfE2e: fmtNum(a['rtfTotal']),
            cpuTimeMs: a['cpuTimeMs'],
            peakTotalPssKb: a['peakTotalPssKb'],
            error: a['error'],
          );
        }
      }
    }

    // ------------------------------------------------------------------
    // Section 4: Apples-to-apples Kotlin vs Dart core LUFS/RMS/peak
    // on IDENTICAL 22,050 Hz mono float32 PCM file (240s track).
    // ------------------------------------------------------------------
    onLog(
      '--- Section 4: Kotlin vs Dart Core LUFS/RMS/Peak (identical PCM) ---',
    );
    final cmpPath = '$fixturesDir/long_240s_44k_stereo.mp3';
    if (File(cmpPath).existsSync()) {
      final prep = await _decodeFile(
        filePath: cmpPath,
        mode: 'temp_pcm_file',
        chunkFrames: 16384,
        targetSampleRateHz: 22050,
        computeNativeDsp: false,
      );
      final pcmPath = prep['tempPcmPath'] as String?;
      final pcmSr = (prep['tempPcmSampleRateHz'] as num?)?.toInt() ?? 22050;
      final pcmCh = (prep['tempPcmChannels'] as num?)?.toInt() ?? 1;
      if (pcmPath != null) {
        try {
          final kotlinTimes = <double>[];
          final dartTimes = <double>[];
          Map<String, Object?>? lastK;
          Map<String, Object?>? lastD;
          for (var iter = 0; iter < 5; iter++) {
            final kRes = await _nativeLufsOnPcm(
              pcmPath: pcmPath,
              sampleRateHz: pcmSr,
              channels: pcmCh,
              chunkFrames: 16384,
            );
            final dRes = await _runCoreLufsIsolate(
              path: pcmPath,
              sampleRateHz: pcmSr,
              channels: pcmCh,
              chunkFrames: 16384,
            );
            lastK = kRes;
            lastD = dRes;
            kotlinTimes.add((kRes['elapsedMs'] as num?)?.toDouble() ?? 0.0);
            dartTimes.add((dRes['elapsedMs'] as num?)?.toDouble() ?? 0.0);
            emitEvent({
              'type': 'kotlin_vs_dart_core_lufs',
              'iteration': iter,
              'kotlin': kRes,
              'dart': dRes,
            });
          }
          onLog(
            'CORE_CMP (240s mono 22kHz) | Kotlin_med=${fmtNum(_percentile(kotlinTimes, 50), 1)}ms '
            'Dart_med=${fmtNum(_percentile(dartTimes, 50), 1)}ms '
            'K_LUFS=${fmtNum((lastK?['dsp'] as Map?)?['lufs'], 3)} '
            'D_LUFS=${fmtNum((lastD?['dsp'] as Map?)?['lufs'], 3)}',
          );
        } finally {
          await _deleteTempFile(pcmPath);
        }
      }
    }

    // ------------------------------------------------------------------
    // Section 5: Cancellation & Recovery test (long 240s FLAC)
    // ------------------------------------------------------------------
    onLog('--- Section 5: Cancellation & Recovery ---');
    final cancelTarget = '$fixturesDir/long_240s_44k_stereo.flac';
    final recoveryTarget = '$fixturesDir/short_15s_44k_stereo.mp3';
    if (File(cancelTarget).existsSync() && File(recoveryTarget).existsSync()) {
      final cancelRes = await _decodeFile(
        filePath: cancelTarget,
        mode: 'temp_pcm_file',
        chunkFrames: 4096,
        targetSampleRateHz: 22050,
        computeNativeDsp: true,
        simulateCancelAfterMs: 40,
      );
      final recoveryRes = await _decodeFile(
        filePath: recoveryTarget,
        mode: 'native_stream',
        chunkFrames: 16384,
        computeNativeDsp: true,
      );
      emitEvent({
        'type': 'cancellation_and_recovery',
        'cancelResult': cancelRes,
        'recoveryResult': recoveryRes,
      });
      onLog(
        'CANCEL cancelled=${cancelRes['cancelled']} '
        'tempCleaned=${cancelRes['tempFileCleanedUp']} '
        'recoveryOk=${recoveryRes['ok']}',
      );
    }

    final cleanedAfter = await _cleanupTempCache();
    final endMem = await _memorySnapshot();
    suiteSw.stop();

    final summary = <String, Object?>{
      'type': 'suite_end',
      'timestampUtc': DateTime.now().toUtc().toIso8601String(),
      'totalSuiteMs': suiteSw.elapsedMicroseconds / 1000.0,
      'corpusPass': corpusPass,
      'corpusErrors': corpusErrors,
      'coldWarmSummary': coldWarmSummary,
      'startMemory': startMem,
      'endMemory': endMem,
      'leakedTempFilesCleaned': cleanedAfter,
    };
    emitEvent(summary);
    await jsonlSink.flush();
    await jsonlSink.close();
    await csvFile.writeAsString('${csvRows.join('\n')}\n');

    onLog('Suite finished in ${fmtNum(suiteSw.elapsedMilliseconds, 0)} ms');
    onLog('Raw JSONL: ${jsonlFile.path}');
    onLog('Summary CSV: ${csvFile.path}');
    return summary;
  }

  static double _percentile(List<double> values, double pct) {
    if (values.isEmpty) return 0.0;
    final sorted = List<double>.from(values)..sort();
    if (sorted.length == 1) return sorted.first;
    final rank = (pct / 100.0) * (sorted.length - 1);
    final lo = rank.floor();
    final hi = rank.ceil();
    if (lo == hi) return sorted[lo];
    final frac = rank - lo;
    return sorted[lo] + (sorted[hi] - sorted[lo]) * frac;
  }
}
