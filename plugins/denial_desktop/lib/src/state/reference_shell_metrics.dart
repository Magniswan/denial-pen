import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;

import 'floating_keyboard_layout.dart';

extension FloatingKeyboardBounds on FloatingKeyboardLayout {
  Rect get inputRect => width > 0 && height > 0
      ? Rect.fromLTWH(
          left, top, width, height,
        ).inflate(FloatingKeyboardLayout.resizeOutset)
      : Rect.zero;
}

class ReferenceShellMetrics {
  const ReferenceShellMetrics._();

  static final resizeOnScreenKeyboard =
      Platform.environment['DENIAL_RESIZE_ON_SCREEN_KEYBOARD'] == '1';

  static bool keyboardResizesWindow(DenialWindow window, Size viewSize) =>
      resizeOnScreenKeyboard &&
      !oskShortcutsAtSides(viewSize) &&
      !window.isLocalFlutter &&
      !window.keyboardInset &&
      (window.transientParentObjectId == null || window.fullscreen);

  static double mobileKeyboardClearance(
    DenialWindow window,
    Size viewSize, {
    required bool visible,
    required bool shortcuts,
  }) => visible && keyboardResizesWindow(window, viewSize)
      ? edgePanelHeight(viewSize, shortcuts: shortcuts).roundToDouble()
      : 0;

  /// The same logical frame is used to paint a phone dialog and route taps.
  static Rect mobileWindowFrame(DenialWindow window, Size stage) {
    final bounds = Offset.zero & stage;
    if (window.transientParentObjectId == null || window.fullscreen) {
      return bounds;
    }
    final size =
        window.geometry?.size ?? window.presentationCoordinateRect.size;
    if (size.isEmpty || stage.isEmpty) return bounds;
    return Alignment.center.inscribe(
      applyBoxFit(BoxFit.scaleDown, size, stage).destination,
      bounds,
    );
  }

  static const double gestureHitWidth = 200.0;
  static const double gestureHitHeight = 60.0;
  static const double gestureBottomInset = -8.0;

  /// Upward drag over which the home pill rises to its full lift.
  static const double gesturePillLiftTravel = 280.0;
  static const double edgePanelGestureWidth = 220.0;
  static const double edgePanelGestureHeight = 28.0;

  /// From the view's bottom edge to the middle of the home pill, whose line
  /// the keyboard's pill shares.
  static const double gesturePillCentre = 12.0;

  /// The keyboard's suggestion strip, on top of the keys.
  static const double oskSuggestionStripHeight = 64.0;
  static const double edgePanelKeysMaxHeight = 338.0;

  /// The row of shortcut keys a portrait keyboard can show above its keys,
  /// with the gap under it.
  static const double oskShortcutRowExtent = 52.0;
  static const double edgePanelMaxHeight =
      edgePanelKeysMaxHeight + oskSuggestionStripHeight;
  static const double edgePanelOpenDistance = 86.0;
  static const double edgePanelDragDistance = edgePanelMaxHeight;
  static const double edgePanelScrollStripWidth = 32.0;
  static const double edgePanelScrollMultiplier = 1.15;

  /// Visual gutter between the outgoing and incoming windows during a
  /// horizontal app switch. The switch animation must travel `width + this`
  /// so the incoming window lands exactly centred.
  static const double appSwitchGap = 18.0;
  static const double statusBarHeight = 48.0;

  static const double statusDragHeight = statusBarHeight;
  static const double quickSettingsPanelHeight = 488.0;
  static const double quickSettingsDragDistance = quickSettingsPanelHeight;

  /// ColorOS-style split shades occupy the complete output while their
  /// internal controls and notification list keep their own safe-area insets.
  static double quickSettingsPanelExtent(Size viewSize) =>
      viewSize.height.clamp(1.0, double.infinity).toDouble();

  static double quickSettingsDragScale(Size viewSize) =>
      quickSettingsDragDistance / quickSettingsPanelExtent(viewSize);

  static Rect gestureRect(Size viewSize) {
    final width = gestureHitWidth.clamp(0.0, viewSize.width);
    final left = (viewSize.width - width) / 2.0;
    final top = viewSize.height - gestureHitHeight - gestureBottomInset;
    return Rect.fromLTWH(left, top, width, gestureHitHeight);
  }

  static Rect edgePanelGestureRect(Size viewSize) {
    final width = edgePanelGestureWidth.clamp(0.0, viewSize.width);
    final top = viewSize.height - edgePanelGestureHeight - gestureBottomInset;
    return Rect.fromLTWH(
      viewSize.width - width,
      top,
      width,
      edgePanelGestureHeight,
    );
  }

  /// A landscape keyboard has its shortcut keys at its sides.
  static bool oskShortcutsAtSides(Size viewSize) =>
      viewSize.width > viewSize.height;

  /// [shortcuts]: a portrait keyboard shows its row of shortcut keys.
  static double edgePanelHeight(Size viewSize, {required bool shortcuts}) {
    if (viewSize.height <= 0.0) {
      return 0.0;
    }
    // The keys take 30% of the view, 40% of a landscape one; the shortcut
    // row and the suggestion strip add to that.
    final landscape = oskShortcutsAtSides(viewSize);
    if (landscape) return floatingKeyboardLayout(viewSize).height;
    final keys = viewSize.width < 360
        ? (viewSize.width * 0.86).clamp(212.0, 280.0)
        : (viewSize.height * 0.30).clamp(0.0, edgePanelKeysMaxHeight);
    final row = shortcuts && !landscape ? oskShortcutRowExtent : 0.0;
    return (keys + row + oskSuggestionStripHeight)
        .clamp(0.0, viewSize.height)
        .toDouble();
  }

  static Rect edgePanelRect(
    Size viewSize,
    double progress, {
    required bool shortcuts,
    FloatingKeyboardPlacement floating = FloatingKeyboardLayout.defaultPlacement,
  }) {
    if (oskShortcutsAtSides(viewSize)) {
      final rect = floatingKeyboardLayout(viewSize, floating).inputRect;
      final travel =
          (viewSize.height - rect.top) * (1 - progress.clamp(0.0, 1.0));
      return rect.translate(0, travel).intersect(Offset.zero & viewSize);
    }
    final height =
        edgePanelHeight(viewSize, shortcuts: shortcuts) *
        progress.clamp(0.0, 1.0);
    return Rect.fromLTWH(0, viewSize.height - height, viewSize.width, height);
  }

  static Rect edgePanelScrollStripRect(
    Size viewSize, {
    required bool shortcuts,
  }) {
    final width = edgePanelScrollStripWidth.clamp(0.0, viewSize.width);
    final panelHeight = edgePanelHeight(viewSize, shortcuts: shortcuts);
    return Rect.fromLTWH(
      viewSize.width - width,
      0,
      width,
      (viewSize.height - panelHeight).clamp(0.0, viewSize.height).toDouble(),
    );
  }

  static List<Rect> softwareKeyboardRegions(
    Size viewSize, {
    required double progress,
    required bool scrollStripVisible,
    required bool shortcuts,
    FloatingKeyboardPlacement floating = FloatingKeyboardLayout.defaultPlacement,
  }) {
    final panel = edgePanelRect(
      viewSize,
      progress,
      shortcuts: shortcuts,
      floating: floating,
    );
    return <Rect>[
      if (panel.height > 0.0) panel,
      if (scrollStripVisible && !oskShortcutsAtSides(viewSize))
        edgePanelScrollStripRect(viewSize, shortcuts: shortcuts),
    ];
  }

  static FloatingKeyboardLayout floatingKeyboardLayout(
    Size viewSize, [
    FloatingKeyboardPlacement placement = FloatingKeyboardLayout.defaultPlacement,
  ]) => FloatingKeyboardLayout(
    viewWidth: viewSize.width,
    viewHeight: viewSize.height,
    offsetX: placement.offsetX,
    offsetY: placement.offsetY,
    scale: placement.scale,
  );

  /// Width of the strip inside each side edge where the Back swipe starts.
  static const double backGestureEdgeWidth = 32.0;

  /// The Back strips stop above the bottom gesture area, as on Android.
  static const double backGestureBottomExclusion =
      gestureHitHeight + gestureBottomInset;

  /// The left and right Back strips, between the status bar and [bottom]:
  /// the bottom gesture area, or the keyboard's top edge while it is open.
  static ({Rect left, Rect right}) backGestureRects(
    Size viewSize, {
    double? bottom,
  }) {
    final top = statusDragHeight.clamp(0.0, viewSize.height).toDouble();
    final limit = viewSize.height - backGestureBottomExclusion;
    final strip = Rect.fromLTRB(
      0,
      top,
      backGestureEdgeWidth.clamp(0.0, viewSize.width / 2).toDouble(),
      (bottom == null || bottom > limit ? limit : bottom)
          .clamp(top, viewSize.height)
          .toDouble(),
    );
    return (
      left: strip,
      right: strip.translate(viewSize.width - strip.width, 0),
    );
  }

  /// Where a system overlay of `surface`'s size sits on a phone: centred
  /// across, and down the space between the status bar and the keyboard as
  /// far as it is open.
  static Rect systemOverlayRect(
    Size viewSize,
    Size surface,
    double keyboardProgress, {
    required bool shortcuts,
  }) {
    final bottom = oskShortcutsAtSides(viewSize)
        ? viewSize.height
        : edgePanelRect(viewSize, keyboardProgress, shortcuts: shortcuts).top;
    final top = statusBarHeight.clamp(0.0, bottom).toDouble();
    return Rect.fromLTWH(
      (viewSize.width - surface.width) / 2.0,
      (top + (bottom - top - surface.height) / 2.0)
          .clamp(0.0, double.infinity)
          .toDouble(),
      surface.width,
      surface.height,
    );
  }

  static Rect statusRect(Size viewSize) {
    return Rect.fromLTWH(
      0,
      0,
      viewSize.width,
      statusDragHeight.clamp(0.0, viewSize.height),
    );
  }
}
