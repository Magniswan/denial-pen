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
      final received = await _invoke(action, app?.id);
      if (action == 'install' || action == 'update' || action == 'remove') {
        progress = null;
        activeId = null;
        phase = '刷新应用列表';
        notifyListeners();
        if (!received) await _invoke('list', null);
        phase = '同步桌面图标';
        notifyListeners();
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

  Future<bool> _invoke(String action, String? id) async {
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
    if (rows != null || action == 'list' || action == 'refresh') {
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
    return rows != null;
  }

  void _transfer(List<String> fields) {
    if (fields.length != 9) return;
    final stage = fields[1];
    final removing = operation == 'remove';
    final done = int.tryParse(fields[7]) ?? 0;
    final size = int.tryParse(fields[8]) ?? 0;
    final ready = int.tryParse(fields[3]) ?? 0;
    final count = int.tryParse(fields[4]) ?? 0;
    final step = count > 0 && ready < count ? ' · ${ready + 1}/$count' : '';
    // Only the last two fields describe the actual transfer (including Zstd).
    // The plan also counts installed components and uses gzip sizes.
    progress = stage == 'download' && size > 0
        ? (done / size).clamp(0.0, 1.0)
        : null;
    phase = switch (stage) {
      'download' => '下载 ${_amount(done)}/${_amount(size)}',
      'resume' => '校验断点数据',
      'connect' => '连接下载服务器',
      'verify' => '校验下载文件',
      'check' => removing ? '卸载前校验$step' : '检查本地组件$step',
      'ready' => removing ? '保留组件 · $ready/$count' : '组件就绪 · $ready/$count',
      'install' => removing ? '恢复所需组件' : '解压组件$step',
      'configure' => removing ? '正在移除应用' : '应用安装配置',
      'sync' => '同步桌面图标',
      _ => phase,
    };
    notifyListeners();
  }

  String _amount(int bytes) => bytes < 1048576
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
}
