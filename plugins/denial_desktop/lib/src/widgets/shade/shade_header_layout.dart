import 'dart:math' as math;

/// Unscaled logical-pixel geometry shared by the native-sized foreground and
/// the scaled shade pages. Short displays keep room for scrollable content.
class ShadeHeaderLayout {
  ShadeHeaderLayout({
    required double height,
    double width = double.infinity,
    required this.scale,
    double topPadding = 0,
    this.textScale = 1,
  }) : narrow = width < 360 && height >= width,
       compact = height < 360 || width < 360,
       statusTop = math.max(
         height < 360 || width < 360 ? 12 : 40 * scale,
         topPadding,
       );

  final bool compact;
  final bool narrow;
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
  double get clockRowHeight =>
      math.max(narrow ? 44 : 0, clockFontSize * textScale);
  double get headerHeight => math.max(
    compact ? 48 : 0,
    clockRowHeight + dateFontSize * textScale + dateGap,
  );
  double get bodyGap => compact ? 8 : 16 * scale;

  // Reserve both 44px actions, their 12-unit gap, and a gap from the clock.
  double get portraitActionWidth => 88 + 12 * scale + 8;

  // Short, wide displays can use all the space between the outer edges.
  double notificationColumnWidth(double width) =>
      width >= 760 ? width * 0.38 : width / 2;
}
