import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'logind_backend.dart';
import 'pen_system_backend.dart';

export 'logind_backend.dart';

final logindServiceProvider = Provider<LogindBackend>((ref) {
  final helper = Platform.environment['DENIAL_PEN_SYSTEM_HELPER'];
  final LogindBackend service = helper != null && helper.startsWith('/')
      ? PenSystemBackend(helper)
      : LogindService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
