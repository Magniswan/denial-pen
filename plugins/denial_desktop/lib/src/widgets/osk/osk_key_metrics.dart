import 'dart:math' as math;

/// Native key proportions; labels and corners follow the actual key bounds.
abstract final class OskKeyMetrics {
  static double gap(double panelWidth) => panelWidth < 360 ? 2.5 : 5;
  static double horizontalPadding(double panelWidth) =>
      panelWidth < 360 ? 4 : 8;
  static double radius(double width, double height) =>
      math.min(6, math.min(width * 0.22, height * 0.18));
  static double letterSize(double width, double height) =>
      math.max(10, math.min(20, math.min((width - 4) * 0.82, height * 0.52)));
  static double functionSize(double width, double height) =>
      math.min(16, letterSize(width, height));
  static double iconSize(double width, double height) =>
      math.max(12, math.min(22, math.min(width - 6, height - 8)));
}
