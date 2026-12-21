import 'dart:ui';

/// Chỉ làm mượt đường viền khi vẽ. Các phép đo vẫn dùng tọa độ gốc.
Path smoothTongueOutline(Path boundary) {
  final extent = boundary.getBounds().longestSide;
  final curve = Path()..fillType = boundary.fillType;
  if (!extent.isFinite || extent <= 0) return curve;

  // Lấy mẫu đều theo chiều dài đường viền để tránh dồn điểm ở góc.
  final spacing = extent / 150;
  for (final loop in boundary.computeMetrics(forceClosed: true)) {
    if (loop.length <= 0) continue;
    final count = (loop.length / spacing).round().clamp(32, 512);
    final step = loop.length / count;
    final samples = List<Offset>.generate(
      count,
      (i) => loop.getTangentForOffset(i * step)!.position,
      growable: false,
    );

    // Lọc vòng qua hai đầu để đường viền khép kín ở chóp.
    const weights = [1, 8, 28, 56, 70, 56, 28, 8, 1];
    final points = List<Offset>.generate(count, (i) {
      var x = 0.0;
      var y = 0.0;
      for (var k = 0; k < weights.length; k++) {
        final sample = samples[(i + k - 4) % count];
        x += sample.dx * weights[k];
        y += sample.dy * weights[k];
      }
      return Offset(x / 256, y / 256);
    }, growable: false);

    // Nối tại trung điểm để các đoạn cong có cùng tiếp tuyến.
    final start = (points.last + points.first) / 2;
    curve.moveTo(start.dx, start.dy);
    for (var i = 0; i < count; i++) {
      final p = points[i];
      final end = (p + points[(i + 1) % count]) / 2;
      curve.quadraticBezierTo(p.dx, p.dy, end.dx, end.dy);
    }
    curve.close();
  }
  return curve;
}
