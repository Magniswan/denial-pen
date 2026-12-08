import 'dart:io';

import 'package:denial_flutter_sdk/environment.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'reference_shell_profile.dart';

/// Scene selection, independent of startup/security policy. Each scene's
/// input publisher also selects its native window-geometry policy.
final referenceShellPresentationProvider =
    NotifierProvider<ReferenceShellPresentation, ReferenceShellProfile>(
      ReferenceShellPresentation.new,
    );

class ReferenceShellPresentation extends Notifier<ReferenceShellProfile> {
  File? _preference;

  @override
  ReferenceShellProfile build() {
    final environment = ref.watch(startupEnvironmentProvider);
    // Only the pen launcher supplies this firmware helper and persistent state
    // directory. Presentation is independent of the compositor's lock policy.
    if (environment['DENIAL_PEN_SYSTEM_HELPER'] == null) {
      return ref.read(referenceShellProfileProvider);
    }
    final directory = environment['XDG_STATE_HOME'];
    if (directory != null && directory.startsWith('/')) {
      final file = _preference = File('$directory/denial/shell-presentation');
      try {
        if (file.existsSync() && file.readAsStringSync().trim() == 'desktop') {
          return ReferenceShellProfile.desktop;
        }
      } on FileSystemException catch (error) {
        debugPrint('Could not read shell presentation: $error');
      }
    }
    return ReferenceShellProfile.mobile;
  }

  void toggle() {
    state = state == ReferenceShellProfile.desktop
        ? ReferenceShellProfile.mobile
        : ReferenceShellProfile.desktop;
    final file = _preference;
    if (file == null) return;
    final staged = File('${file.path}.$pid.tmp');
    try {
      file.parent.createSync(recursive: true);
      staged.writeAsStringSync('${state.name}\n', flush: true);
      staged.renameSync(file.path);
    } on FileSystemException catch (error) {
      debugPrint('Could not save shell presentation: $error');
    }
  }
}

/// Native geometry supplies the mobile status strip for either startup profile.
final mobilePresentationTopInsetProvider = Provider<double>((ref) => 0.0);
