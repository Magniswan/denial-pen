import 'dart:async';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;

import 'app_center_controller.dart';

List<LocalFlutterApplication> penAppCenterApplications(
  Map<String, String> environment,
) {
  final bridge = environment['DENIAL_APP_CENTER'];
  if (bridge == null || bridge.isEmpty) return const [];
  AppCenterController? controller;
  return [
    LocalFlutterApplication(
      id: 'org.denialwm.PenAppCenter',
      title: '应用中心',
      icon: Icons.apps_rounded,
      categories: const ['System', '应用管理'],
      defaultSize: const Size(420, 540),
      minimumSize: const Size(160, 128),
      builder: (context, window) {
        final scope = ProviderScope.containerOf(context, listen: false);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          home: _CenterPage(
            controller: controller ??= AppCenterController(
              bridge,
              onOpen: (id, executable) => scope
                  .read(denialBridgeProvider)
                  .launchDesktopApplication(id, [executable]),
              onChanged: () => scope
                  .read(homeGridControllerProvider.notifier)
                  .refreshDesktopApps(),
            ),
            close: window.close,
          ),
        );
      },
    ),
  ];
}

ThemeData _theme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xff147367),
    brightness: brightness,
  ),
  fontFamilyFallback: const ['Noto Sans CJK SC', 'sans-serif'],
);

class _CenterPage extends StatefulWidget {
  const _CenterPage({required this.controller, required this.close});
  final AppCenterController controller;
  final VoidCallback close;
  @override
  State<_CenterPage> createState() => _CenterPageState();
}

class _CenterPageState extends State<_CenterPage> {
  bool installedOnly = false;
  String? confirmId;

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.run('list'));
  }

  void act(String action, CatalogApp app) {
    setState(() => confirmId = null);
    unawaited(widget.controller.run(action, app: app));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.controller;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final apps = store.apps
              .where((app) => installedOnly ? app.installed : app.listed)
              .toList();
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
            itemCount: 1 + apps.length,
            itemBuilder: (context, index) {
              if (index > 0) return card(apps[index - 1], colors);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: '关闭应用中心',
                        onPressed: widget.close,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const Expanded(
                        child: Text(
                          '应用中心',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '刷新在线目录',
                        onPressed: store.busy
                            ? null
                            : () => store.run('refresh'),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('应用库')),
                      ButtonSegment(value: true, label: Text('已安装')),
                    ],
                    selected: {installedOnly},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) => setState(() {
                      installedOnly = selection.first;
                      confirmId = null;
                    }),
                  ),
                  if (store.busy && store.activeId == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                  if (store.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          store.error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ),
                  if (apps.isEmpty && store.loaded)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        installedOnly ? '还没有安装应用' : '此机型暂无上架应用',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget card(CatalogApp app, ColorScheme colors) {
    final store = widget.controller;
    final working = store.activeId == app.id;
    final confirming = confirmId == app.id;
    final (icon, tint) = switch (app.id) {
      'localsend' => (Icons.swap_horiz_rounded, colors.primary),
      'piliplus' => (Icons.live_tv_rounded, colors.tertiary),
      'yeteasemusic' => (Icons.music_note_rounded, colors.secondary),
      _ => (Icons.widgets_outlined, colors.primary),
    };
    final label = app.id == 'yeteasemusic' ? 'YetEaseMusic' : app.name;
    final bytes = app.downloadBytes;
    final detail = !app.listed
        ? '已下架'
        : app.hasUpdate
        ? '可更新 · ${_size(bytes!)}'
        : app.installed
        ? '已安装'
        : bytes != null
        ? '下载 ${_size(bytes)}'
        : '可安装';
    final action = !app.installed
        ? 'install'
        : app.hasUpdate
        ? 'update'
        : 'open';
    return Container(
      key: ValueKey(app.id),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Icon(icon, color: tint, size: 24),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (working) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: store.progress),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                store.progress == null
                    ? store.phase
                    : '${store.phase} · ${(store.progress! * 100).floor()}%',
              ),
            ),
          ] else if (confirming) ...[
            const SizedBox(height: 8),
            const Text('卸载应用？应用数据会保留。'),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () => setState(() => confirmId = null),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: store.busy ? null : () => act('remove', app),
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                  child: const Text('确认卸载'),
                ),
              ],
            ),
          ] else
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                if (installedOnly)
                  IconButton(
                    tooltip: '卸载 $label',
                    onPressed: store.busy
                        ? null
                        : () => setState(() => confirmId = app.id),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                if (app.hasUpdate && installedOnly)
                  TextButton(
                    onPressed: store.busy ? null : () => act('open', app),
                    child: const Text('打开'),
                  ),
                FilledButton.tonal(
                  onPressed: store.busy ? null : () => act(action, app),
                  child: Text(switch (action) {
                    'install' => '安装',
                    'update' => '更新',
                    _ => '打开',
                  }),
                ),
              ],
            ),
        ],
      ),
    );
  }

  String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
