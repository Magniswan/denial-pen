import 'dart:io';

import 'package:denial_dart_shell/app_center/app_center_controller.dart';
import 'package:denial_dart_shell/app_center/app_center_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Store extends AppCenterController {
  _Store() : super('', onOpen: (_, _) => true, onChanged: () async {}) {
    loaded = true;
    apps = [
      for (final id in ['localsend', 'epiphany', 'yeteasemusic'])
        CatalogApp.fromJson({
          'id': id,
          'title': id == 'epiphany' ? '网页浏览器（测试版）' : 'LocalSend',
          'installed': id != 'epiphany',
          'bytes': 12345678,
        }),
    ];
  }
  @override
  Future<void> run(String action, {CatalogApp? app}) async {
    if (action == 'list') return;
    activeId = app?.id;
    operation = action;
    progress = .5;
    phase = '下载中';
    notifyListeners();
  }
}

void main() {
  test('bridge progress uses transfer bytes and applies committed rows before icon refresh', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final script = File('${dir.path}/bridge.sh');
    await script.writeAsString(r'''
case "$1" in
  install)
    echo 'DENIAL_TASK download sample 10 11 900 1000 25 50'
    echo 'DENIAL_TASK configure - 11 11 1000 1000 0 0'
    echo 'DENIAL_APPS [{"id":"sample","title":"Sample","installed":true,"bytes":0}]' ;;
  remove)
    echo 'DENIAL_TASK ready runtime 1 2 800 900 0 0'
    echo 'DENIAL_TASK configure - 2 2 900 900 0 0'
    echo 'DENIAL_APPS [{"id":"sample","title":"Sample","installed":false,"bytes":50}]' ;;
  *) exit 1 ;;
esac
''');
    final states = <bool>[];
    late AppCenterController store;
    store = AppCenterController(
      script.path,
      onOpen: (_, _) => false,
      onChanged: () async {
        states.add(store.apps.single.installed);
      },
    );
    final events = <(String, double?)>[];
    store.addListener(() => events.add((store.phase, store.progress)));
    await store.run(
      'install',
      app: CatalogApp.fromJson({
        'id': 'sample',
        'title': 'Sample',
        'installed': false,
      }),
    );
    expect(store.error, isNull);
    expect(events.any((e) => e.$2 == .5), isTrue);
    expect(events.any((e) => e.$2 == 1), isFalse);
    events.clear();
    await store.run('remove', app: store.apps.single);
    expect(store.error, isNull);
    expect(events.every((e) => e.$2 == null && !e.$1.contains('安装')), isTrue);
    expect(states, [true, false]);
    store.dispose();
  });
  testWidgets('resize, manage installed apps and show progress', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _Store();
    await tester.pumpWidget(
      MaterialApp(
        home: AppCenterPage(controller: store, close: () {}),
      ),
    );
    for (final size in [
      const Size(160, 128),
      const Size(240, 640),
      const Size(640, 240),
      const Size(320, 160),
      const Size(480, 192),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (size.width >= 320)
        expect(find.text('更新').first.hitTestable(), findsOneWidget);
    }
    await tester.tap(find.textContaining('已安装').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('卸载 LocalSend'));
    await tester.pumpAndSettle();
    expect(find.text('确认卸载'), findsOneWidget);
    expect(find.text('取消').hitTestable(), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更新').first);
    await tester.pump();
    expect(find.textContaining('50%'), findsOneWidget);
  });
}
