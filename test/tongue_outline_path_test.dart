import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/ui/components/tongue_outline_path.dart';

void main() {
  test('Smooth contour keeps the tongue extent, concavity and closed seam', () {
    // A diagonal staircase with a recessed edge along the right side.
    final raw = Path()..moveTo(0, 0);
    for (int i = 1; i <= 50; i++) {
      raw.lineTo(i * 4, (i - 1) * 2);
      raw.lineTo(i * 4, i * 2);
    }
    raw
      ..lineTo(200, 150)
      ..lineTo(162, 165)
      ..lineTo(200, 180)
      ..lineTo(200, 300)
      ..lineTo(0, 300)
      ..close();
    final originalLength = raw.computeMetrics().single.length;
    final smooth = smoothTongueOutline(raw);
    final metric = smooth.computeMetrics().single;
    expect(metric.isClosed, isTrue);
    expect(raw.computeMetrics().single.length, originalLength);
    expect(smooth.contains(const Offset(190, 165)), isFalse);
    expect(smooth.contains(const Offset(150, 165)), isTrue);
    expect(smooth.getBounds().width, closeTo(200, 0.1));
    expect(smooth.getBounds().height, closeTo(300, 2));
    // The sampled diagonal should now be continuous instead of alternating
    // vertical and horizontal segments. Its ideal slope is 1/2.
    var checks = 0;
    for (double d = 0; d < metric.length; d += 0.5) {
      final tangent = metric.getTangentForOffset(d)!;
      final p = tangent.position;
      if (p.dx < 10 || p.dx > 190 || p.dy > 100) continue;
      checks++;
      expect(p.dy, closeTo(p.dx / 2 - 1, 0.6));
      expect(tangent.vector.direction, closeTo(math.atan(0.5), 0.23));
    }
    expect(checks, greaterThan(350));
    final first = metric.getTangentForOffset(0)!;
    final last = metric.getTangentForOffset(metric.length)!;
    expect((first.position - last.position).distance, lessThan(0.01));
    expect((first.vector - last.vector).distance, lessThan(0.02));
  });

  test('Empty and multi-loop legacy contours keep separate boundaries', () {
    expect(smoothTongueOutline(Path()).computeMetrics(), isEmpty);
    final raw = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(const Rect.fromLTWH(0, 0, 200, 300))
      ..addRect(const Rect.fromLTWH(50, 50, 100, 100));
    final outline = smoothTongueOutline(raw);
    expect(outline.computeMetrics(), hasLength(2));
    expect(outline.contains(const Offset(100, 100)), isFalse);
    expect(outline.contains(const Offset(25, 200)), isTrue);
  });
}
