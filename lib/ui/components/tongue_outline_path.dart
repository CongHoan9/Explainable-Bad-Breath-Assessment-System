import 'dart:ui';

/// Produces a display-only curve. The original mask, region geometry and
/// bounding box continue to use the unsmoothed coordinates.
Path smoothTongueOutline(Path boundary) {
  final extent = boundary.getBounds().longestSide;
  final curve = Path()..fillType = boundary.fillType;
  if (!extent.isFinite || extent <= 0) return curve;

  // A pixel staircase has many vertices at corners and few on straight runs.
  // Sample by arc length instead, at the same relative spacing at any zoom.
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

    // Circular binomial filter. Wrap at both ends to avoid a seam at the tip.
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

    // Joining at midpoints gives adjacent Béziers the same tangent, including
    // the last-to-first join, without overshoot at concave edges.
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
