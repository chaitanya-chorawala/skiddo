import 'package:material_ui/material_ui.dart';

import 'services/benchmark_runner.dart';

void main() {
  runApp(const SkiddoPcmDspPocApp());
}

class SkiddoPcmDspPocApp extends StatelessWidget {
  const SkiddoPcmDspPocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skiddo 0.5c PCM/DSP PoC',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const BenchmarkHomePage(),
    );
  }
}

class BenchmarkHomePage extends StatefulWidget {
  const BenchmarkHomePage({super.key});

  @override
  State<BenchmarkHomePage> createState() => _BenchmarkHomePageState();
}

class _BenchmarkHomePageState extends State<BenchmarkHomePage> {
  final BenchmarkRunner _runner = BenchmarkRunner();
  final List<String> _logs = <String>[];
  bool _running = false;
  String _status = 'Idle';

  @override
  void initState() {
    super.initState();
    _checkAutoRun();
  }

  Future<void> _checkAutoRun() async {
    try {
      final env = await _runner.getEnvironment();
      _appendLog(
        'Device: ${env['model']} (Android ${env['release']}, API ${env['sdkInt']})',
      );
      if (env['autoRun'] == true && mounted) {
        await _runSuite();
      }
    } catch (e) {
      _appendLog('Env error: $e');
    }
  }

  void _appendLog(String line) {
    debugPrint('[SKIDDO_05C] $line');
    if (!mounted) return;
    setState(() {
      _logs.add(line);
    });
  }

  Future<void> _runSuite() async {
    if (_running) return;
    setState(() {
      _running = true;
      _status = 'Running...';
      _logs.clear();
    });
    try {
      final summary = await _runner.runFullSuite(onLog: _appendLog);
      if (!mounted) return;
      setState(() {
        _status =
            'DONE (pass=${summary['corpusPass']}, err=${summary['corpusErrors']})';
      });
      debugPrint('[SKIDDO_05C] SUITE_COMPLETE');
    } catch (e, st) {
      _appendLog('FATAL: $e\n$st');
      if (!mounted) return;
      setState(() {
        _status = 'FAILED';
      });
      debugPrint('[SKIDDO_05C] SUITE_FAILED: $e');
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Skiddo 0.5c PCM/DSP PoC')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Status: $_status'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _running ? null : _runSuite,
              child: Text(
                _running ? 'Benchmark Running...' : 'Run Full Benchmark',
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _logs.length,
                itemBuilder: (_, idx) => Text(
                  _logs[idx],
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
