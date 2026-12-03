import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/logind.dart';
import 'logind_protocol.dart';

/// Session-scoped adapter for firmware without logind. It keeps the shell's
/// existing capability checks and explicit power confirmation flow.
class PenSystemBackend implements LogindBackend {
  PenSystemBackend(this.helper);

  final String helper;
  final _snapshots = StreamController<LogindSnapshot>.broadcast(sync: true);
  LogindSnapshot _current = LogindSnapshot.unavailable();
  bool _disposed = false;

  @override
  Stream<LogindSnapshot> get snapshots => _snapshots.stream;
  @override
  LogindSnapshot get currentSnapshot => _current;
  @override
  Future<void> start() => refresh();

  Future<ProcessResult> _run(String action) async {
    final process = await Process.start('/bin/sh', [helper, action]);
    final output = utf8.decoder.bind(process.stdout).join();
    final errors = utf8.decoder.bind(process.stderr).join();
    final status = await process.exitCode.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        throw TimeoutException('Device power helper timed out');
      },
    );
    return ProcessResult(process.pid, status, await output, await errors);
  }

  @override
  Future<void> refresh() async {
    if (_disposed) return;
    LogindSnapshot next;
    try {
      final result = await _run('status');
      if (result.exitCode != 0) throw StateError('Device profile unavailable');
      final values =
          jsonDecode(result.stdout as String) as Map<String, dynamic>;
      next = LogindSnapshot(
        serviceAvailable: true,
        capabilities: {
          for (final action in LogindAction.values)
            action: parseLogindCapability(
              values[action.method] as String? ?? 'na',
            ),
        },
        inhibitors: const [],
      );
    } on Object {
      next = LogindSnapshot.unavailable();
    }
    if (!_disposed && next != _current) {
      _current = next;
      _snapshots.add(next);
    }
  }

  @override
  Future<void> perform(LogindAction action) async {
    await refresh();
    if (_disposed || !_current.capabilityFor(action).canRequest) {
      throw const LogindActionUnavailableException(
        'Device power action is unavailable',
      );
    }
    final result = await _run(action.method);
    if (result.exitCode != 0) {
      throw const LogindActionUnavailableException(
        'Device rejected the power request',
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _snapshots.close();
  }
}
