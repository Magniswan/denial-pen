import 'dart:math' as math;

/// Unscaled logical-pixel geometry shared by the native-sized foreground and
/// the scaled shade pages. Short displays keep room for scrollable content.
class ShadeHeaderLayout {
  ShadeHeaderLayout({
    required double height,
    required this.scale,
    double topPadding = 0,
    this.textScale = 1,
  }) : compact = height < 360,
       statusTop = math.max(height < 360 ? 12 : 40 * scale, topPadding);

  final bool compact;
  final double scale;
  final double textScale;
  final double statusTop;

  double get statusHeight =>
      compact ? math.max(24, 18 * textScale) : 18 * scale;
  double get contentTop =>
      statusTop + statusHeight + (compact ? 8 : 12 * scale);
  double get clockFontSize => compact ? 28 : 66;
  double get dateFontSize => compact ? 14 : 26;
  double get dateGap => compact ? 4 : 12;
  double get headerHeight => math.max(
    compact ? 48 : 0,
    (clockFontSize + dateFontSize) * textScale + dateGap,
  );
  double get bodyGap => compact ? 8 : 16 * scale;
}
