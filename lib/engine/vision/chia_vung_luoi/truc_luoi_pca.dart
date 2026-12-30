import 'dart:math' as math;

import '../kieu_du_lieu_thi_giac.dart';

/// Ước lượng trục và chiều gốc–đầu từ mặt nạ, không phụ thuộc giao diện.
abstract final class TongueAxis {
  static TongueLandmarks suggestDefaultLandmarks(TongueMasks masks) =>
      _estimateLandmarks(masks, forPortrait: false)!;

  static TongueLandmarks? estimatePortraitLandmarks(
    TongueMasks masks, {
    bool requireDirection = false,
  }) => _estimateLandmarks(
    masks,
    forPortrait: true,
    requireDirection: requireDirection,
  );

  static TongueLandmarks? _estimateLandmarks(
    TongueMasks masks, {
    required bool forPortrait,
    bool requireDirection = false,
  }) {
    final w = masks.width;
    final h = masks.height;
    final labels = masks.labels;
    var count = 0;
    var sumX = 0.0;
    var sumY = 0.0;

    for (var i = 0; i < labels.length; i++) {
      if (labels[i] > 0) {
        sumX += (i % w);
        sumY += (i ~/ w);
        count++;
      }
    }
    if (count < 6) {
      if (forPortrait) return null;
      return TongueLandmarks(
        base: PixelPoint(w * 0.5, h * 0.2),
        tip: PixelPoint(w * 0.5, h * 0.8),
        useVisibleLimits: true,
        confirmed: false,
      );
    }

    final cx = sumX / count;
    final cy = sumY / count;
    var cxx = 0.0;
    var cyy = 0.0;
    var cxy = 0.0;

    for (var i = 0; i < labels.length; i++) {
      if (labels[i] > 0) {
        final dx = (i % w) - cx;
        final dy = (i ~/ w) - cy;
        cxx += dx * dx;
        cyy += dy * dy;
        cxy += dx * dy;
      }
    }

    final spread = cxx + cyy;
    final axisStrength = math.sqrt((cxx - cyy) * (cxx - cyy) + 4 * cxy * cxy);
    final angle = !forPortrait && axisStrength < 0.14 * spread
        ? math.pi / 2
        : 0.5 * math.atan2(2.0 * cxy, cxx - cyy);
    var vx = math.cos(angle);
    var vy = math.sin(angle);

    ({double start, double end, double widthA, double widthB}) profile(
      double ax,
      double ay,
    ) {
      var start = double.infinity;
      var end = double.negativeInfinity;
      for (var i = 0; i < labels.length; i++) {
        if (labels[i] == 0) continue;
        final t = ((i % w) - cx) * ax + ((i ~/ w) - cy) * ay;
        start = math.min(start, t);
        end = math.max(end, t);
      }
      final span = math.max(1.0, end - start);
      return (
        start: start,
        end: end,
        widthA: _estimateLocalWidth(
          masks,
          cx,
          cy,
          ax,
          ay,
          start + span * 0.20,
          span * 0.10,
        ),
        widthB: _estimateLocalWidth(
          masks,
          cx,
          cy,
          ax,
          ay,
          end - span * 0.20,
          span * 0.10,
        ),
      );
    }

    double taper(double a, double b) =>
        math.max(a, b) / math.max(1, math.min(a, b));
    const minimumTaper = 1.20;
    var selected = profile(vx, vy);
    if (forPortrait && taper(selected.widthA, selected.widthB) < minimumTaper) {
      // Với lưỡi bè ngang, thử cả trục vuông góc để tìm đầu thuôn hơn.
      final perpendicular = profile(-vy, vx);
      if (taper(perpendicular.widthA, perpendicular.widthB) >= 1.35) {
        final acrossX = -vy;
        vy = vx;
        vx = acrossX;
        selected = perpendicular;
      } else if (spread == 0 || axisStrength < 0.08 * spread) {
        return null;
      }
    }

    // Trục chính không phân biệt được cuống và chóp nếu hình đối xứng.
    if (requireDirection &&
        (selected.widthA <= 0 ||
            selected.widthB <= 0 ||
            taper(selected.widthA, selected.widthB) <= minimumTaper)) {
      return null;
    }

    final tMin = selected.start;
    final tMax = selected.end;
    final span = math.max(1.0, tMax - tMin);
    final tA = tMin + span * 0.06;
    final tB = tMax - span * 0.06;
    final maxX = math.max(1, w - 2).toDouble();
    final maxY = math.max(1, h - 2).toDouble();

    PixelPoint inFrame(double t) {
      final dx = vx * t;
      final dy = vy * t;
      if (!forPortrait) {
        return PixelPoint(
          (cx + dx).clamp(1.0, maxX),
          (cy + dy).clamp(1.0, maxY),
        );
      }
      // Shorten the axis at the frame edge without changing its direction.
      double limit(double origin, double step, int lastPixel) {
        if (step > 0) return (lastPixel - origin) / step;
        if (step < 0) return -origin / step;
        return double.infinity;
      }

      final fraction = math.min(
        1.0,
        math.min(limit(cx, dx, w - 1), limit(cy, dy, h - 1)),
      );
      final x = (cx + dx * fraction).clamp(0.0, w - 1.0);
      final y = (cy + dy * fraction).clamp(0.0, h - 1.0);
      if (labels[y.floor() * w + x.floor()] > 0) return PixelPoint(x, y);

      var nearest = 0;
      var bestDistance = double.infinity;
      for (var i = 0; i < labels.length; i++) {
        if (labels[i] == 0) continue;
        final offsetX = i % w - x;
        final offsetY = i ~/ w - y;
        final distance = offsetX * offsetX + offsetY * offsetY;
        if (distance < bestDistance) {
          nearest = i;
          bestDistance = distance;
        }
      }
      return PixelPoint((nearest % w).toDouble(), (nearest ~/ w).toDouble());
    }

    final pA = inFrame(tA);
    final pB = inFrame(tB);
    if (forPortrait) {
      final deltaX = pB.x - pA.x;
      final deltaY = pB.y - pA.y;
      if (deltaX * deltaX + deltaY * deltaY < 4) return null;
    }

    final isVertical = vy.abs() >= vx.abs();
    final aComesFirst = isVertical ? pA.y <= pB.y : pA.x <= pB.x;
    var aIsBase = aComesFirst;
    if (forPortrait || !isVertical) {
      final widthRatio = forPortrait ? minimumTaper : 1.12;
      if (selected.widthA > selected.widthB * widthRatio) {
        aIsBase = true;
      } else if (selected.widthB > selected.widthA * widthRatio) {
        aIsBase = false;
      }
    }

    return TongueLandmarks(
      base: aIsBase ? pA : pB,
      tip: aIsBase ? pB : pA,
      useVisibleLimits: true,
      confirmed: false,
    );
  }

  static double _estimateLocalWidth(
    TongueMasks masks,
    double cx,
    double cy,
    double vx,
    double vy,
    double targetT,
    double halfBand,
  ) {
    final w = masks.width;
    final labels = masks.labels;
    var sMin = double.infinity;
    var sMax = -double.infinity;
    for (var i = 0; i < labels.length; i++) {
      if (labels[i] > 0) {
        final dx = (i % w) - cx;
        final dy = (i ~/ w) - cy;
        final t = dx * vx + dy * vy;
        if ((t - targetT).abs() <= halfBand) {
          final s = dx * vy - dy * vx;
          if (s < sMin) sMin = s;
          if (s > sMax) sMax = s;
        }
      }
    }
    return (sMin.isFinite && sMax >= sMin) ? (sMax - sMin) : 0.0;
  }
}
