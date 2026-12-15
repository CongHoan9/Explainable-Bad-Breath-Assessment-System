import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../model/questionnaire_models.dart';
import '../../model/coating_coverage_display.dart';
import 'tongue_geometry.dart';
import 'vision_types.dart';

class ContourExtraction {
  final List<NormalizedPoint> normalizedPoints;
  final String svgPath;
  final int viewBoxWidth;
  final int viewBoxHeight;

  const ContourExtraction({
    required this.normalizedPoints,
    required this.svgPath,
    required this.viewBoxWidth,
    required this.viewBoxHeight,
  });
}

class RegionDividerGeometry {
  final List<List<NormalizedPoint>> dividerPolylines;
  final Map<String, NormalizedPoint> regionCentroids;
  final String dividerSvgPath;
  final List<NormalizedPoint> gridFrame;

  const RegionDividerGeometry({
    required this.dividerPolylines,
    required this.regionCentroids,
    required this.dividerSvgPath,
    this.gridFrame = const [],
  });
}

/// Pure-Dart geometry visualizer & SVG/Path extractor replacing Python OpenCV/NumPy helpers.
/// - Extracts outer tongue contour (pixel edges + Douglas-Peucker) as normalized points and SVG path.
/// - Computes PCA principal axis to suggest initial base/tip landmarks at any tongue angle.
/// - Draws the A–F dividers from the same geometry used to count each region.
/// - Renders pixel-accurate coating & region overlay RGBA buffers / ui.Image for Flutter CustomPaint.
class TongueMaskVisualizer {
  const TongueMaskVisualizer._();

  static const List<String> _regionLetters = <String>[
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
  ];

  static TongueLandmarks suggestDefaultLandmarks(TongueMasks masks) =>
      _estimateLandmarks(masks, forPortrait: false)!;

  static TongueLandmarks? estimatePortraitLandmarks(TongueMasks masks) =>
      _estimateLandmarks(masks, forPortrait: true);

  static TongueLandmarks? _estimateLandmarks(
    TongueMasks masks, {
    required bool forPortrait,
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
      // A broad tongue can have a side-to-side principal axis. Check the
      // perpendicular direction for a clear wide base and narrow tip.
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

  static ContourExtraction extractTongueContour(
    TongueMasks masks, {
    double? simplifyEpsilonPx,
  }) {
    final w = masks.width;
    final h = masks.height;
    // Treat coated and uncoated tongue as one surface. Outer loops run
    // clockwise in image coordinates. Holes have negative signed area.
    final edges = _boundaryEdges(w, h, masks.tongueMask(), 1).single;
    var outside = <PixelPoint>[];
    var largestArea = 0.0;
    for (final loop in _traceLoops(edges, w + 1)) {
      var area = 0.0;
      var prev = loop.last;
      for (final pt in loop) {
        area += prev.x * pt.y - pt.x * prev.y;
        prev = pt;
      }
      if (area > largestArea) {
        largestArea = area;
        outside = loop;
      }
    }
    final candidate = outside.length > 4
        ? _simplifyClosedPolygon(outside, simplifyEpsilonPx ?? 0.5)
        : outside;
    final simplified = candidate.length >= 3 ? candidate : outside;

    final normalized = List<NormalizedPoint>.generate(
      simplified.length,
      (i) => NormalizedPoint(
        (simplified[i].x / w).clamp(0.0, 1.0),
        (simplified[i].y / h).clamp(0.0, 1.0),
      ),
      growable: false,
    );

    final sb = StringBuffer();
    for (var i = 0; i < simplified.length; i++) {
      final pt = simplified[i];
      sb.write(i == 0 ? 'M' : 'L');
      sb.write('${pt.x.toStringAsFixed(1)},${pt.y.toStringAsFixed(1)} ');
    }
    if (simplified.isNotEmpty) sb.write('Z');

    return ContourExtraction(
      normalizedPoints: normalized,
      svgPath: sb.toString().trim(),
      viewBoxWidth: w,
      viewBoxHeight: h,
    );
  }

  static List<PixelPoint> _simplifyClosedPolygon(
    List<PixelPoint> points,
    double epsilon,
  ) {
    final p0 = points.first;
    var farIdx = points.length ~/ 2;
    var maxDistSq = -1.0;
    for (var i = 1; i < points.length; i++) {
      final ddx = points[i].x - p0.x;
      final ddy = points[i].y - p0.y;
      final d2 = ddx * ddx + ddy * ddy;
      if (d2 > maxDistSq) {
        maxDistSq = d2;
        farIdx = i;
      }
    }
    final firstHalf = _rdp(points.sublist(0, farIdx + 1), epsilon);
    final secondHalfInput = <PixelPoint>[...points.sublist(farIdx), p0];
    final secondHalf = _rdp(secondHalfInput, epsilon);
    final merged = <PixelPoint>[...firstHalf];
    if (secondHalf.length > 2) {
      merged.addAll(secondHalf.sublist(1, secondHalf.length - 1));
    }
    return merged;
  }

  static List<PixelPoint> _rdp(List<PixelPoint> points, double epsilon) {
    if (points.length <= 2) return points;
    final start = points.first;
    final end = points.last;
    var maxDist = -1.0;
    var index = 0;
    for (var i = 1; i < points.length - 1; i++) {
      final d = _perpendicularDistance(points[i], start, end);
      if (d > maxDist) {
        maxDist = d;
        index = i;
      }
    }
    if (maxDist > epsilon) {
      final left = _rdp(points.sublist(0, index + 1), epsilon);
      final right = _rdp(points.sublist(index), epsilon);
      return <PixelPoint>[...left.sublist(0, left.length - 1), ...right];
    }
    return <PixelPoint>[start, end];
  }

  @pragma('vm:prefer-inline')
  static double _perpendicularDistance(
    PixelPoint p,
    PixelPoint a,
    PixelPoint b,
  ) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-9) {
      return math.sqrt((p.x - a.x) * (p.x - a.x) + (p.y - a.y) * (p.y - a.y));
    }
    return (dy * p.x - dx * p.y + b.x * a.y - b.y * a.x).abs() / len;
  }

  static RegionDividerGeometry extractRegionDividers(
    TongueMasks masks,
    TongueLandmarks landmarks, {
    PartitionResult? partition,
  }) {
    final w = masks.width;
    final h = masks.height;
    final TongueGrid grid;
    try {
      grid = partition?.grid ?? TongueGeometry.grid(masks, landmarks);
    } on ArgumentError {
      return const RegionDividerGeometry(
        dividerPolylines: [],
        regionCentroids: {},
        dividerSvgPath: '',
      );
    }
    // Keep the full oriented frame. Clamping corners individually would
    // bend the grid near a photo edge. Clip the canvas at paint time.
    NormalizedPoint normalize(PixelPoint p) =>
        NormalizedPoint(p.x / w, p.y / h);
    final corners = [
      grid.point(grid.start, grid.left),
      grid.point(grid.start, grid.right),
      grid.point(grid.end, grid.right),
      grid.point(grid.end, grid.left),
    ];
    final allRaw = <List<PixelPoint>>[
      for (final c in [1, 2])
        [
          grid.point(grid.start, grid.columnEdge(c)),
          grid.point(grid.end, grid.columnEdge(c)),
        ],
      [grid.point(grid.middle, grid.left), grid.point(grid.middle, grid.right)],
    ];
    final normalizedPolylines = [
      for (final line in allRaw) line.map(normalize).toList(growable: false),
    ];

    final sb = StringBuffer();
    for (final line in [corners, ...allRaw]) {
      for (var idx = 0; idx < line.length; idx++) {
        sb.write(idx == 0 ? 'M' : 'L');
        sb.write(
          '${line[idx].x.toStringAsFixed(1)},${line[idx].y.toStringAsFixed(1)} ',
        );
      }
      if (identical(line, corners)) sb.write("Z ");
    }

    final centroids = <String, NormalizedPoint>{};
    if (partition != null && partition.regions.length == w * h) {
      final sx = Float64List(6);
      final sy = Float64List(6);
      final cnt = Int32List(6);
      for (var i = 0; i < partition.regions.length; i++) {
        final r = partition.regions[i];
        if (r >= 1 && r <= 6) {
          sx[r - 1] += (i % w);
          sy[r - 1] += (i ~/ w);
          cnt[r - 1]++;
        }
      }
      final nearest = Int32List(6)..fillRange(0, 6, -1);
      final distance = Float64List(6)..fillRange(0, 6, double.infinity);
      for (var i = 0; i < partition.regions.length; i++) {
        final region = partition.regions[i] - 1;
        if (region < 0 || region >= 6 || cnt[region] == 0) continue;
        final dx = i % w + 0.5 - sx[region] / cnt[region];
        final dy = i ~/ w + 0.5 - sy[region] / cnt[region];
        final squared = dx * dx + dy * dy;
        if (squared < distance[region]) {
          distance[region] = squared;
          nearest[region] = i;
        }
      }
      for (var r = 0; r < 6; r++) {
        if (nearest[r] >= 0) {
          centroids[_regionLetters[r]] = NormalizedPoint(
            (nearest[r] % w + 0.5) / w,
            (nearest[r] ~/ w + 0.5) / h,
          );
        }
      }
    }

    return RegionDividerGeometry(
      gridFrame: corners.map(normalize).toList(growable: false),
      dividerPolylines: normalizedPolylines,
      regionCentroids: centroids,
      dividerSvgPath: sb.toString().trim(),
    );
  }

  /// Traces every pixel boundary, including separate fragments and holes.
  /// Region counting and display both use the same partition labels.
  static Map<int, List<List<NormalizedPoint>>> extractRegionOutlines(
    int width,
    int height,
    PartitionResult partition,
  ) {
    final edges = _boundaryEdges(width, height, partition.regions, 6);
    final result = <int, List<List<NormalizedPoint>>>{};
    for (var region = 0; region < edges.length; region++) {
      final loops = <List<NormalizedPoint>>[];
      for (final points in _traceLoops(edges[region], width + 1)) {
        final simplified = _simplifyClosedPolygon(points, 0.5);
        final outline = simplified.length >= 3 ? simplified : points;
        loops.add([
          for (final point in outline)
            NormalizedPoint(point.x / width, point.y / height),
        ]);
      }
      if (loops.isNotEmpty) result[region] = loops;
    }
    return result;
  }

  static List<Set<int>> _boundaryEdges(
    int width,
    int height,
    Uint8List labels,
    int count,
  ) {
    final stride = width + 1;
    final edges = List.generate(count, (_) => <int>{});
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = y * width + x;
        final region = labels[pixel];
        if (region < 1 || region > count) continue;
        final boundary = edges[region - 1];
        final vertex = y * stride + x;
        if (y == 0 || labels[pixel - width] != region) {
          boundary.add(vertex * 4);
        }
        if (x == width - 1 || labels[pixel + 1] != region) {
          boundary.add((vertex + 1) * 4 + 1);
        }
        if (y == height - 1 || labels[pixel + width] != region) {
          boundary.add((vertex + stride + 1) * 4 + 2);
        }
        if (x == 0 || labels[pixel - 1] != region) {
          boundary.add((vertex + stride) * 4 + 3);
        }
      }
    }

    return edges;
  }

  static Iterable<List<PixelPoint>> _traceLoops(
    Set<int> remaining,
    int stride,
  ) sync* {
    const dx = [1, 0, -1, 0];
    const dy = [0, 1, 0, -1];
    while (remaining.isNotEmpty) {
      final firstVertex = remaining.first ~/ 4;
      var edge = remaining.first;
      final points = <PixelPoint>[];
      while (remaining.remove(edge)) {
        final vertex = edge ~/ 4;
        final direction = edge % 4;
        final x = vertex % stride;
        final y = vertex ~/ stride;
        points.add(PixelPoint(x.toDouble(), y.toDouble()));
        final nextVertex = (y + dy[direction]) * stride + x + dx[direction];
        if (nextVertex == firstVertex) break;
        // Turn toward the enclosed pixels at diagonal contacts so that
        // neighboring fragments retain their own closed boundaries.
        for (final turn in [1, 0, 3, 2]) {
          final candidate = nextVertex * 4 + (direction + turn) % 4;
          if (remaining.contains(candidate)) {
            edge = candidate;
            break;
          }
        }
      }
      if (points.length < 3) continue;
      yield points;
    }
  }

  /// Draws sparse colored dots only on pixels classified as coating.
  static Uint8List renderOverlayRgba(
    TongueMasks masks, {
    PartitionResult? partition,
    bool showCoatingOverlay = true,
    bool showRegionTint = true,
  }) {
    final rgba = Uint8List(masks.width * masks.height * 4);
    if (!showCoatingOverlay) return rgba;
    final step = math.max(3, math.min(masks.width, masks.height) ~/ 100);
    final radius = math.max(0, step ~/ 5);
    for (var y = step ~/ 2; y < masks.height; y += step) {
      for (var x = step ~/ 2; x < masks.width; x += step) {
        final index = y * masks.width + x;
        if (masks.labels[index] != 2) continue;
        final region = partition == null ? 0 : partition.regions[index] - 1;
        if (region < 0) continue;
        final coverage =
            partition != null &&
                region >= 0 &&
                region < partition.coverage.length
            ? partition.coverage[region].coveragePercent
            : 40.0;
        final color = CoatingCoverageDisplay.color(coverage);
        for (var dy = -radius; dy <= radius; dy++) {
          for (var dx = -radius; dx <= radius; dx++) {
            final px = x + dx;
            final py = y + dy;
            if (px < 0 || py < 0 || px >= masks.width || py >= masks.height) {
              continue;
            }
            final pixel = py * masks.width + px;
            if (masks.labels[pixel] != 2) continue;
            if (partition != null && partition.regions[pixel] != region + 1) {
              continue;
            }
            final offset = pixel * 4;
            rgba[offset] = (color >> 16) & 255;
            rgba[offset + 1] = (color >> 8) & 255;
            rgba[offset + 2] = color & 255;
            rgba[offset + 3] = 225;
          }
        }
      }
    }
    return rgba;
  }

  static Future<ui.Image> renderOverlayImage(
    TongueMasks masks, {
    PartitionResult? partition,
    bool showCoatingOverlay = true,
    bool showRegionTint = true,
  }) {
    final rgba = renderOverlayRgba(
      masks,
      partition: partition,
      showCoatingOverlay: showCoatingOverlay,
      showRegionTint: showRegionTint,
    );
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      masks.width,
      masks.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}
