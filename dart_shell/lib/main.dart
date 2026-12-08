import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_clock/denial_clock.dart';
import 'package:denial_desktop/denial_desktop.dart';
import 'package:denial_flutter_sdk/shell.dart';
import 'package:denial_launcher/denial_launcher.dart';
import 'package:denial_pets/denial_pets.dart';
import 'package:denial_top_bar/denial_top_bar.dart';

import 'app_center/app_center.dart';

Future<void> main() async {
  final emojiFont = Platform.environment['DENIAL_EMOJI_FONT'];
  if (emojiFont != null) {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final font = await File(emojiFont).readAsBytes();
      await (FontLoader(
        'Denial Emoji',
      )..addFont(Future.value(ByteData.sublistView(font)))).load();
    } on FileSystemException catch (error) {
      debugPrint('Denial emoji font unavailable: $error');
    }
  }
  await runDenialShell(
    localApplications: (environment) =>
        penAppCenterApplications(environment.values),
    shell: const ReferenceDesktop(
      surfaces: [TopBarPlugin(), DesktopClockPlugin()],
      workArea: TopBarWorkArea(),
      launcher: LauncherPlugin(),
      actions: [OpenApplicationsAction()],
      petHolds: PerchHolds(),
      petShadows: ContactShadows(),
    ).createShell(),
  );
}
