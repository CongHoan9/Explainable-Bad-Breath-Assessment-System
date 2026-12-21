/// Chọn màu hiển thị theo độ phủ rêu, tách biệt với mức nguy cơ.
class CoatingCoverageDisplay {
  const CoatingCoverageDisplay._();

  static const green = 0xFF35D477;
  static const yellow = 0xFFFFD23F;
  static const red = 0xFFFF5252;

  static int color(double percent) {
    if (percent >= 70) return red;
    if (percent >= 40) return yellow;
    return green;
  }

  static String percent(double value) =>
      '${value.clamp(0, 100).toStringAsFixed(1)}%';
}
