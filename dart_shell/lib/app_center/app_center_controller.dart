import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class CatalogApp {
  CatalogApp.fromJson(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['title'] as String,
      installed = row['installed'] as bool,
      downloadBytes = row['bytes'] as int?,
      listed = row['listed'] != false;

  final String id;
  final String name;
  final bool installed;
  final int? downloadBytes;
  final bool listed;
  bool get hasUpdate => installed && listed && (downloadBytes ?? 0) > 0;
}

/// One controller per desktop session so closing the window keeps a transfer
/// running and reopening it shows the same progress.
class AppCenterController extends ChangeNotifier {
  AppCenterController(
    this.bridge, {
    required this.onOpen,
    required this.onChanged,
  });
  final String bridge;
  final bool Function(String desktopId, String executable) onOpen;
  final AsyncCallback onChanged;
  List<CatalogApp> apps = const [];
  bool loaded = false;
  String? operation;
  String? activeId;
  String? error;
  String phase = '';
  double? progress;

  bool get busy => operation != null;

  Future<void> run(String action, {CatalogApp? app}) async {
    if (busy) return;
    operation = action;
    activeId = app?.id;
    error = null;
    progress = null;
    phase = switch (action) {
      'install' || 'update' => '准备下载',
      'remove' => '正在卸载',
      'open' => '正在打开',
      _ => '读取应用目录',
    };
    notifyListeners();
    try {
      await _invoke(action, app?.id);
      if (action == 'install' || action == 'update' || action == 'remove') {
        await _invoke('list', null);
        await onChanged();
      }
    } on Exception catch (failure) {
      error = failure.toString().replaceFirst('Exception: ', '');
    } finally {
      operation = null;
      activeId = null;
      progress = null;
      notifyListeners();
    }
  }

  Future<void> _invoke(String action, String? id) async {
    final process = await Process.start('/bin/sh', [
      bridge,
      action,
      if (id != null) id,
    ]);
    var lastLine = '';
    List<CatalogApp>? rows;
    List<String>? launch;
    void consume(String line) {
      if (line.startsWith('DENIAL_APPS ')) {
        final values =
            jsonDecode(line.substring('DENIAL_APPS '.length)) as List;
        rows = values
            .cast<Map<String, dynamic>>()
            .map(CatalogApp.fromJson)
            .toList();
      } else if (line.startsWith('DENIAL_OPEN\t')) {
        launch = line.split('\t');
      } else if (line.startsWith('DENIAL_TASK ')) {
        _transfer(line.split(' '));
      } else if (line.trim().isNotEmpty) {
        lastLine = line.trim();
      }
    }

    Future<void> drain(Stream<List<int>> stream) => stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach(consume);
    await Future.wait([drain(process.stdout), drain(process.stderr)]);
    final code = await process.exitCode;
    if (code != 0) {
      throw Exception(
        code == 75
            ? '另一个安装任务正在进行，请稍后重试'
            : lastLine.isEmpty
            ? '操作失败（$code）'
            : lastLine,
      );
    }
    if (action == 'list' || action == 'refresh') {
      if (rows == null) throw const FormatException('应用目录没有返回数据');
      apps = rows!;
      loaded = true;
    }
    if (action == 'open') {
      final command = launch;
      if (command == null ||
          command.length != 3 ||
          !onOpen(command[1], command[2])) {
        throw Exception('桌面未能启动此应用');
      }
    }
  }

  void _transfer(List<String> fields) {
    if (fields.length != 9) return;
    final total = int.tryParse(fields[6]) ?? 0;
    final done =
        (int.tryParse(fields[5]) ?? 0) + (int.tryParse(fields[7]) ?? 0);
    progress = total > 0 ? (done / total).clamp(0.0, 1.0) : null;
    phase = switch (fields[1]) {
      'download' || 'resume' => '正在下载',
      'connect' => '连接服务器',
      'verify' || 'check' => '正在校验',
      'install' || 'ready' => '安装组件',
      'configure' => '正在配置',
      _ => phase,
    };
    notifyListeners();
  }
}
