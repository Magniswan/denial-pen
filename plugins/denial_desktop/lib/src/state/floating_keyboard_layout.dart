import 'dart:math' as math;

typedef FloatingKeyboardPlacement = ({
  double offsetX,
  double offsetY,
  double scale,
});

/// The dragged side on each axis: -1 for left/top, 1 for right/bottom.
typedef KeyboardResizeHandle = ({int x, int y});

/// Floating keyboard bounds in output coordinates, shared by paint and input.
class FloatingKeyboardLayout {
  FloatingKeyboardLayout({
    required this.viewWidth,
    required this.viewHeight,
    double offsetX = 0,
    double offsetY = 0,
    double scale = 1,
  }) : baseWidth = math.max(0, math.min(560, viewWidth - 24)),
       baseHeight = math.max(0, math.min(320, viewHeight - 44)),
       scale = scale.clamp(minScale, maxScale).toDouble() {
    // Let the keys move past the edges while keeping enough of the toolbar
    // on screen to bring the keyboard back.
    final visibleWidth = math.min(width, 112.0);
    final toolbarBottom = math.min(
      height,
      (contentInset + toolbarHeight) * this.scale,
    );
    final visibleHeight = math.min(
      toolbarBottom,
      (toolbarHeight - 8) * this.scale,
    );
    left = (anchorLeft + offsetX)
        .clamp(visibleWidth - width, viewWidth - visibleWidth)
        .toDouble();
    top = (anchorTop + offsetY)
        .clamp(
          visibleHeight - toolbarBottom,
          math.max(
            0,
            viewHeight -
                contentInset * this.scale -
                visibleHeight -
                bottomClearance,
          ),
        )
        .toDouble();
  }

  static const defaultPlacement = (offsetX: 0.0, offsetY: 0.0, scale: 1.0);
  static const minScale = 0.75;
  static const maxScale = 1.0;
  static const bottomClearance = 28.0;
  static const double toolbarHeight = 44;
  // The border can also be grabbed from the empty space just outside it.
  static const resizeOutset = 12.0;
  static const contentInset = 8.0;

  final double viewWidth;
  final double viewHeight;
  final double baseWidth;
  final double baseHeight;
  final double scale;
  double get width => baseWidth * scale;
  double get height => baseHeight * scale;
  double get anchorLeft => (viewWidth - width) / 2;
  double get anchorTop => math.max(0, viewHeight - height - bottomClearance);
  late final double left;
  late final double top;
  FloatingKeyboardPlacement get placement =>
      (offsetX: left - anchorLeft, offsetY: top - anchorTop, scale: scale);

  /// Coordinates are relative to the visible frame, including its outside reach.
  KeyboardResizeHandle? handleAt(double x, double y) {
    final inset = contentInset * scale;
    if (width <= 0 ||
        height <= 0 ||
        x < -resizeOutset ||
        x >= width + resizeOutset ||
        y < -resizeOutset ||
        y >= height + resizeOutset ||
        (x >= inset && x < width - inset && y >= inset && y < height - inset)) {
      return null;
    }
    int side(double position, double extent) {
      final corner = math.min(24.0, extent / 2);
      if (position < corner) return -1;
      if (position >= extent - corner) return 1;
      return 0;
    }

    return (x: side(x, width), y: side(y, height));
  }

  /// Pointer travel is measured in output coordinates from the start of the drag.
  FloatingKeyboardLayout resized(
    KeyboardResizeHandle handle,
    double dx,
    double dy,
  ) {
    final axisX = baseWidth * handle.x;
    final axisY = baseHeight * handle.y;
    final lengthSquared = axisX * axisX + axisY * axisY;
    if (lengthSquared == 0) return this;
    // Project a corner drag onto the diagonal of the original keyboard.
    return scaledTo(scale + (dx * axisX + dy * axisY) / lengthSquared, handle);
  }

  FloatingKeyboardLayout scaledTo(double target, KeyboardResizeHandle handle) {
    final next = target.clamp(minScale, maxScale).toDouble();
    if (next == scale) return this;
    // Offsets are relative to the bottom centre. Keep the opposite edge's
    // midpoint (or the opposite corner) under the same output coordinate.
    final dw = baseWidth * (next - scale);
    final dh = baseHeight * (next - scale);
    return FloatingKeyboardLayout(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      scale: next,
      offsetX: placement.offsetX + dw * handle.x / 2,
      offsetY: placement.offsetY + dh * (1 + handle.y) / 2,
    );
  }
}
