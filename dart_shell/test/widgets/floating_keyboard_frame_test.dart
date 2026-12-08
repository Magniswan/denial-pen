import 'package:denial_desktop/src/state/floating_keyboard_layout.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/floating_keyboard_frame.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('border drags, key taps and app taps reach their own targets', (
    tester,
  ) async {
    const view = Size(960, 266);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = view;
    addTearDown(tester.view.reset);

    var placement = FloatingKeyboardLayout.defaultPlacement;
    var appTaps = 0;
    final typed = <String?>[];
    var toolbarTravel = Offset.zero;
    FloatingKeyboardLayout layout() =>
        ReferenceShellMetrics.floatingKeyboardLayout(view, placement);
    final original = layout();
    await tester.pumpWidget(
      DenialLocalizationScope(
        child: TapRegionSurface(
          child: StatefulBuilder(
            builder: (context, setState) => Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => appTaps++,
                  ),
                ),
                Positioned.fromRect(
                  rect: layout().inputRect,
                  child: FloatingKeyboardFrame(
                    layout: layout(),
                    onResize: (next) => setState(() => placement = next),
                    child: ShellOskPanel(
                      floating: true,
                      onMove: (delta) =>
                          toolbarTravel += delta * placement.scale,
                      onKey: (intent) => typed.add(intent.text),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final drag = await tester.startGesture(
      original.inputRect.centerRight - const Offset(2, 0),
    );
    await drag.moveBy(const Offset(-112, 0));
    await tester.pump();
    expect(placement.scale, closeTo(0.8, 1e-9));
    expect(layout().left, original.left);
    await drag.up();
    await tester.pump();
    expect(typed, isEmpty);
    expect(toolbarTravel, Offset.zero);

    await tester.tap(find.text('q'));
    await tester.pump();
    expect(typed, ['q']);
    final toolbar = Offset(layout().left + 25, layout().top + 20);
    final move = await tester.startGesture(toolbar);
    await move.moveBy(const Offset(36, 0));
    await tester.pump();
    await move.moveBy(const Offset(20, 0));
    await move.up();
    expect(toolbarTravel.dx, greaterThanOrEqualTo(19.99));
    expect(placement.scale, closeTo(0.8, 1e-9));

    expect(
      ReferenceShellMetrics.softwareKeyboardRegions(
        view,
        progress: 1,
        scrollStripVisible: false,
        shortcuts: false,
        floating: placement,
      ),
      [layout().inputRect],
    );
    final freed = original.inputRect.centerRight - const Offset(20, 0);
    expect(layout().inputRect.contains(freed), isFalse);
    await tester.tapAt(freed);
    expect(appTaps, 1);
    expect(typed, ['q']);
  });
}
