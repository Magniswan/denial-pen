import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app in front, filling the screen at rest. Whenever the apps move,
/// the app deck draws them instead and this stage stays laid out but
/// transparent, so the app keeps its surface and backdrop.
///
/// A window opened over apps, such as a dialog, draws over them: [behind]
/// holds them, the farthest first.
class MobilePrimaryWindowStage extends ConsumerWidget {
  const MobilePrimaryWindowStage({
    super.key,
    required this.currentWindow,
    this.behind = const <DenialWindow>[],
    required this.opacity,
  });

  final DenialWindow currentWindow;
  final List<DenialWindow> behind;
  final double opacity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = currentWindow;
    final viewSize = MediaQuery.sizeOf(context);
    final (keyboardVisible, shortcuts) = ref.watch(
      referenceShellProvider.select(
        (state) => (state.edgePanelVisible, state.oskShortcuts),
      ),
    );
    // The parent chain stays stable whether the deck or the stage shows the
    // app: rebuilding it would recreate a transparent app's glass.
    return Opacity(
      opacity: opacity,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            for (final app in [...behind, window])
              Positioned.fromRect(
                key: ValueKey<int>(app.objectId),
                rect: ReferenceShellMetrics.mobileWindowFrame(
                  app,
                  Size(
                    constraints.maxWidth,
                    (constraints.maxHeight -
                            ReferenceShellMetrics.mobileKeyboardClearance(
                              app,
                              viewSize,
                              visible: keyboardVisible,
                              shortcuts: shortcuts,
                            ))
                        .clamp(1.0, constraints.maxHeight),
                  ),
                ),
                child: WindowContentRect(
                  contentPadding: const EdgeInsets.only(
                    top: ReferenceShellMetrics.statusBarHeight,
                  ),
                  window: app,
                  active: app.objectId == window.objectId,
                  applyBackdrop:
                      app.objectId != window.objectId || behind.isEmpty,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
