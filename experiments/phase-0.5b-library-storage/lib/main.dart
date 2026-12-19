import 'dart:convert';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';

import 'db/poc_database.dart';
import 'platform/mediastore_client.dart';
import 'services/library_benchmark_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = PocDatabase(driftDatabase(name: 'skiddo_poc_05b'));
  final client = MediaStoreClient();
  final service = LibraryBenchmarkService(db: db, client: client);
  runApp(LibraryPocApp(db: db, client: client, service: service));
}

class LibraryPocApp extends StatelessWidget {
  const LibraryPocApp({
    super.key,
    required this.db,
    required this.client,
    required this.service,
  });

  final PocDatabase db;
  final MediaStoreClient client;
  final LibraryBenchmarkService service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skiddo 0.5b Library PoC',
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: PocHomeScreen(db: db, client: client, service: service),
    );
  }
}

class PocHomeScreen extends StatefulWidget {
  const PocHomeScreen({
    super.key,
    required this.db,
    required this.client,
    required this.service,
  });

  final PocDatabase db;
  final MediaStoreClient client;
  final LibraryBenchmarkService service;

  @override
  State<PocHomeScreen> createState() => _PocHomeScreenState();
}

class _PocHomeScreenState extends State<PocHomeScreen> {
  bool _busy = false;
  String _permText = 'Unknown';
  final List<String> _log = [];

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  void _append(String label, Object payload) {
    final line = '$label: ${jsonEncode(payload)}';
    debugPrint('[POC05B] $line');
    setState(() {
      _log.insert(0, line);
      if (_log.length > 60) _log.removeLast();
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      _append('ERROR', {'msg': e.toString()});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshStatus() async {
    final status = await widget.client.getPermissionStatus();
    setState(() => _permText = '${status.requiredPermission}: ${status.status}');
    _append('permission', {
      'sdk': status.sdkInt,
      'perm': status.requiredPermission,
      'granted': status.granted,
      'status': status.status,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Skiddo 0.5b Library PoC')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Permission: $_permText'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  final s = await widget.client.requestPermission();
                                  setState(
                                    () => _permText = '${s.requiredPermission}: ${s.status}',
                                  );
                                  _append('request_permission', {
                                    'granted': s.granted,
                                    'status': s.status,
                                  });
                                }),
                        child: const Text('Request Permission'),
                      ),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _run(_refreshStatus),
                        child: const Text('Check Permission'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final r = await widget.service.scanMediaStore(
                                incremental: false,
                                relativePathPrefix: 'Music/skiddo_poc_05b/',
                              );
                              _append('scan_full_poc', r);
                            }),
                    child: const Text('Full Scan (PoC Dir)'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final r = await widget.service.scanMediaStore(
                                incremental: true,
                                relativePathPrefix: 'Music/skiddo_poc_05b/',
                              );
                              _append('scan_incr_poc', r);
                            }),
                    child: const Text('Incremental Scan'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final r = await widget.service.scanMediaStore(
                                incremental: false,
                                pageSize: 100,
                              );
                              _append('scan_full_all', r);
                            }),
                    child: const Text('Full Scan (All Device Audio)'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final r = await widget.service.hashAllIndexedTracks();
                              _append('sha256_all', r);
                            }),
                    child: const Text('Hash Indexed Tracks'),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final p = await widget.db.inspectPragmas();
                              final rt = await widget.client.getRuntimeSnapshot();
                              _append('db_pragmas', p);
                              _append('runtime', rt);
                            }),
                    child: const Text('Inspect DB & PSS'),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              for (final n in [100, 500, 1000]) {
                                final r = await widget.service.runSyntheticDbBenchmark(n);
                                _append('db_bench_$n', r);
                              }
                            }),
                    child: const Text('DB Bench 100/500/1k'),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await widget.db.delete(widget.db.fileReferences).go();
                              await widget.db.delete(widget.db.tracks).go();
                              await widget.db.delete(widget.db.scanState).go();
                              _append('db_cleared', {'ok': true});
                            }),
                    child: const Text('Clear DB'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Log Output', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    _log.join('\n'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
