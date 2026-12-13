import 'dart:async';

import 'package:flutter/material.dart';

import 'app_center_controller.dart';

class AppCenterPage extends StatefulWidget {
  const AppCenterPage({required this.controller, required this.close});
  final AppCenterController controller;
  final VoidCallback close;
  @override
  State<AppCenterPage> createState() => _AppCenterPageState();
}

class _AppCenterPageState extends State<AppCenterPage> {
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

          return LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth;
              final short = box.maxHeight < 260;
              final compact = width >= 300 && (short || width > box.maxHeight);
              final back = IconButton(
                tooltip: '关闭应用中心',
                onPressed: widget.close,
                icon: const Icon(Icons.arrow_back_rounded),
              );
              final refresh = IconButton(
                tooltip: '刷新在线目录',
                onPressed: store.busy ? null : () => store.run('refresh'),
                icon: const Icon(Icons.refresh_rounded),
              );
              const title = FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '应用中心',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
              );
              Widget tab(bool mine) {
                final selected = installedOnly == mine;
                final count = store.apps
                    .where((a) => mine ? a.installed : a.listed)
                    .length;
                final name = mine ? '已安装' : '应用库';
                return Expanded(
                  child: Semantics(
                    selected: selected,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: selected
                            ? colors.primary
                            : colors.surfaceContainer,
                        foregroundColor: selected
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: () => setState(() {
                        installedOnly = mine;
                        confirmId = null;
                      }),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(store.loaded ? '$name  $count' : name),
                      ),
                    ),
                  ),
                );
              }

              final tabs = Row(
                children: [tab(false), const SizedBox(width: 4), tab(true)],
              );
              final header = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      back,
                      if (!compact || width >= 416)
                        const Expanded(child: title),
                      if (compact) Expanded(flex: 2, child: tabs),
                      refresh,
                    ],
                  ),
                  if (!compact) tabs,
                  if (store.busy) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          store.progress == null
                              ? store.phase
                              : '${store.phase} · ${(store.progress! * 100).floor()}%',
                          style: TextStyle(fontSize: 13, color: colors.primary),
                        ),
                      ),
                    ),
                    LinearProgressIndicator(
                      minHeight: 3,
                      value: store.progress,
                    ),
                  ],
                ],
              );
              final pin = compact || box.maxHeight >= 250;
              final columns = width >= 560 ? 2 : 1;
              final rows = (apps.length + columns - 1) ~/ columns;
              return Column(
                children: [
                  if (pin) header,
                  Expanded(
                    child: ListView.builder(
                      key: ValueKey((installedOnly, columns, compact, pin)),
                      padding: EdgeInsets.symmetric(
                        horizontal: width < 240 ? 5 : 10,
                        vertical: 4,
                      ),
                      itemCount: 1 + rows,
                      itemBuilder: (context, i) {
                        if (i == 0)
                          return Column(
                            children: [
                              if (!pin) header,
                              if (store.error != null)
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    store.error!,
                                    style: TextStyle(color: colors.error),
                                  ),
                                )
                              else if (apps.isEmpty &&
                                  !store.busy &&
                                  store.loaded)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  child: Text(
                                    installedOnly ? '还没有安装应用' : '此机型暂无上架应用',
                                  ),
                                ),
                            ],
                          );
                        final start = (i - 1) * columns;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: card(apps[start], colors)),
                              if (columns == 2) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: start + 1 < apps.length
                                      ? card(apps[start + 1], colors)
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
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
    final (icon, tint, description) = switch (app.id) {
      'localsend' => (
        Icons.swap_horiz_rounded,
        const Color(0xff00796b),
        '局域网传文件',
      ),
      'piliplus' => (Icons.live_tv_rounded, const Color(0xffc03568), '视频与直播'),
      'yeteasemusic' => (
        Icons.music_note_rounded,
        const Color(0xffc44331),
        '网易云音乐',
      ),
      'fluffychat' => (
        Icons.forum_rounded,
        const Color(0xff7052b6),
        'Matrix 聊天',
      ),
      'epiphany' => (Icons.public_rounded, const Color(0xff2167bd), '浏览网页'),
      'stock-miniapp' => (Icons.home_rounded, colors.primary, '原厂首页'),
      _ => (Icons.widgets_rounded, colors.primary, ''),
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
        ? '预计 ${_size(bytes)}'
        : '可安装';
    final action = !app.installed
        ? 'install'
        : app.hasUpdate
        ? 'update'
        : 'open';

    final primary = FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(58, 36),
        backgroundColor: action == 'open' ? colors.secondaryContainer : null,
        foregroundColor: action == 'open' ? colors.onSecondaryContainer : null,
      ),
      onPressed: store.busy ? null : () => act(action, app),
      child: Text(switch (action) {
        'install' => '安装',
        'update' => '更新',
        _ => '打开',
      }),
    );
    final remove = IconButton(
      tooltip: '卸载 $label',
      onPressed: store.busy ? null : () => setState(() => confirmId = app.id),
      icon: const Icon(Icons.delete_outline_rounded, size: 20),
    );
    return LayoutBuilder(
      key: ValueKey(app.id),
      builder: (context, box) {
        final inline = box.maxWidth >= (installedOnly ? 304 : 246);
        final showActions = !working && !confirming;
        final extra = installedOnly && app.hasUpdate;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!confirming)
                Row(
                  children: [
                    if (box.maxWidth >= 190) ...[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: Colors.white),
                      ),
                      const SizedBox(width: 9),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (description.isNotEmpty)
                            Text(
                              description,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          Text(
                            working
                                ? switch (store.operation) {
                                    'remove' => '卸载中',
                                    'update' => '更新中',
                                    'install' => '安装中',
                                    _ => store.phase,
                                  }
                                : detail,
                            style: TextStyle(
                              fontSize: 12,
                              color: app.hasUpdate
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (inline && showActions) ...[
                      primary,
                      if (installedOnly) remove,
                    ],
                  ],
                ),
              if (confirming) ...[
                const SizedBox(height: 8),
                Text('卸载 $label？应用数据会保留。'),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => confirmId = null),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: store.busy ? null : () => act('remove', app),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                      child: const Text('确认卸载'),
                    ),
                  ],
                ),
              ] else if (!working && (!inline || extra))
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    if (extra)
                      TextButton(
                        onPressed: store.busy ? null : () => act('open', app),
                        child: const Text('打开'),
                      ),
                    if (!inline) ...[primary, if (installedOnly) remove],
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
