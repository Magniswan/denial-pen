import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;

import 'app_center_controller.dart';
import 'app_center_page.dart';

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
          home: AppCenterPage(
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
