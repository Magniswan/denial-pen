import 'dart:math' as math;

import 'package:denial_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';

import '../../state/floating_keyboard_layout.dart';

/// An independently hit-tested resize border above the floating keyboard.
class FloatingKeyboardFrame extends StatefulWidget {
  const FloatingKeyboardFrame({
    required this.layout,
    required this.onResize,
    required this.child,
    super.key,
  });

  final FloatingKeyboardLayout layout;
  final ValueChanged<FloatingKeyboardPlacement> onResize;
  final Widget child;

  @override
  State<FloatingKeyboardFrame> createState() => _FloatingKeyboardFrameState();
}

class _FloatingKeyboardFrameState extends State<FloatingKeyboardFrame> {
  static const _outset = FloatingKeyboardLayout.resizeOutset;
  ({
    int pointer,
    Offset origin,
    FloatingKeyboardLayout layout,
    KeyboardResizeHandle handle,
  })?
  _drag;
  KeyboardResizeHandle? _hover;

  KeyboardResizeHandle? _handleAt(Offset local) =>
      widget.layout.handleAt(local.dx - _outset, local.dy - _outset);

  void _start(PointerDownEvent event) {
    final handle = _handleAt(event.localPosition);
    if (_drag != null || event.buttons != kPrimaryButton || handle == null) {
      return;
    }
    setState(() {
      _drag = (
        pointer: event.pointer,
        origin: event.position,
        layout: widget.layout,
        handle: handle,
      );
    });
  }

  void _move(PointerMoveEvent event) {
    final drag = _drag;
    if (drag == null || event.pointer != drag.pointer) return;
    final delta = event.position - drag.origin;
    widget.onResize(
      drag.layout.resized(drag.handle, delta.dx, delta.dy).placement,
    );
  }

  void _end(PointerEvent event) {
    if (event.pointer == _drag?.pointer) setState(() => _drag = null);
  }

  @override
  void didUpdateWidget(FloatingKeyboardFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.layout.viewWidth != oldWidget.layout.viewWidth ||
        widget.layout.viewHeight != oldWidget.layout.viewHeight) {
      _drag = null;
    }
  }

  void _setHover(KeyboardResizeHandle? handle) {
    if (_hover != handle) setState(() => _hover = handle);
  }

  MouseCursor get _cursor => switch (_drag?.handle ?? _hover) {
    null => MouseCursor.defer,
    (x: 0, y: _) => ShellMouseCursors.verticalResize,
    (x: _, y: 0) => ShellMouseCursors.horizontalResize,
    (x: final x, y: final y) when x == y =>
      ShellMouseCursors.diagonalNwSeResize,
    _ => ShellMouseCursors.diagonalNeSwResize,
  };

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final theme = context.shellTheme;
    final smaller = layout.scaledTo(layout.scale - 0.05, (x: 0, y: -1));
    final larger = layout.scaledTo(layout.scale + 0.05, (x: 0, y: -1));
    String percent(double scale) => '${(scale * 100).round()}%';

    return TextFieldTapRegion(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: '调整键盘大小',
        value: percent(layout.scale),
        decreasedValue: percent(smaller.scale),
        increasedValue: percent(larger.scale),
        onDecrease: smaller.scale < layout.scale
            ? () => widget.onResize(smaller.placement)
            : null,
        onIncrease: larger.scale > layout.scale
            ? () => widget.onResize(larger.placement)
            : null,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: const EdgeInsets.all(_outset),
              child: FittedBox(
                child: SizedBox(
                  width: layout.baseWidth,
                  height: layout.baseHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.panelColor(
                        context.shellColors.panelBackground,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(
                        FloatingKeyboardLayout.contentInset,
                      ),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
            MouseRegion(
              opaque: false,
              hitTestBehavior: HitTestBehavior.deferToChild,
              cursor: _cursor,
              onEnter: (event) => _setHover(_handleAt(event.localPosition)),
              onHover: (event) => _setHover(_handleAt(event.localPosition)),
              onExit: (_) => _setHover(null),
              child: Listener(
                onPointerDown: _start,
                onPointerMove: _move,
                onPointerUp: _end,
                onPointerCancel: _end,
                child: CustomPaint(
                  painter: _KeyboardBorder(
                    layout: layout,
                    accent: theme.accent,
                    surface: context.shellColors.panelBackground,
                    active: _drag != null || _hover != null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyboardBorder extends CustomPainter {
  const _KeyboardBorder({
    required this.layout,
    required this.accent,
    required this.surface,
    required this.active,
  });

  final FloatingKeyboardLayout layout;
  final Color accent;
  final Color surface;
  final bool active;

  @override
  bool hitTest(Offset position) =>
      layout.handleAt(
        position.dx - FloatingKeyboardLayout.resizeOutset,
        position.dy - FloatingKeyboardLayout.resizeOutset,
      ) !=
      null;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(
      FloatingKeyboardLayout.resizeOutset,
    );
    if (rect.isEmpty) return;
    final radius = math.min(12 * layout.scale, rect.shortestSide / 2);
    final frame = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final pen = Paint()..style = PaintingStyle.stroke;
    // A solid backing keeps the accent visible over arbitrary app content.
    canvas.drawRRect(
      frame,
      pen
        ..color = surface
        ..strokeWidth = active ? 5 : 4,
    );
    canvas.drawRRect(
      frame,
      pen
        ..color = accent.withValues(alpha: active ? 1 : 0.78)
        ..strokeWidth = active ? 2.5 : 1.5,
    );

    final reach = math.min(20 * layout.scale, rect.shortestSide / 2);
    final corner = Path()
      ..moveTo(0, reach)
      ..lineTo(0, radius)
      ..arcToPoint(Offset(radius, 0), radius: Radius.circular(radius))
      ..lineTo(reach, 0);
    pen
      ..color = accent
      ..strokeWidth = active ? 4 : 3
      ..strokeCap = StrokeCap.round;
    for (final (origin, sx, sy) in [
      (rect.topLeft, 1.0, 1.0),
      (rect.topRight, -1.0, 1.0),
      (rect.bottomLeft, 1.0, -1.0),
      (rect.bottomRight, -1.0, -1.0),
    ]) {
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.scale(sx, sy);
      canvas.drawPath(corner, pen);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_KeyboardBorder old) =>
      layout.width != old.layout.width ||
      layout.height != old.layout.height ||
      active != old.active ||
      accent != old.accent ||
      surface != old.surface;
}
