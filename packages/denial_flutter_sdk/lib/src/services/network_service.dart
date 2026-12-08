import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'network_backend.dart';
import 'network_service_backend.dart';
import 'pen_wifi_backend.dart';

export 'network_backend.dart';
export 'network_service_backend.dart';

final networkServiceProvider = Provider<NetworkBackend>((ref) {
  final helper = Platform.environment['DENIAL_PEN_WIFI_HELPER'];
  final NetworkBackend service = helper != null && helper.startsWith('/')
      ? PenWifiBackend(helper)
      : NetworkService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
