import 'dart:math' as math;
import 'dart:typed_data';

import 'vision_types.dart';

/// Splits the tongue along the directed base-to-tip axis.
/// A–C are on the base half and D–F are on the tip half.
class TongueGeometry {
  const TongueGeometry._();

  static const List<String> _regionNames = <String>[
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
  ];

  /// Use both ends of the posterior line, in either order. The projection
  /// of the tip keeps the axis perpendicular even when the photo is rotated.
  static TongueLandmarks? fromPosteriorLine(
    PixelPoint first,
    PixelPoint second,
    PixelPoint tip,
  ) {
    final dx = second.x - first.x;
    final dy = second.y - first.y;
    final norm = dx * dx + dy * dy;
    if (!norm.isFinite || norm < 4) return null;
    final u = ((tip.x - first.x) * dx + (tip.y - first.y) * dy) / norm;
    if (!u.isFinite || u <= 0 || u >= 1) return null;
    final base = PixelPoint(first.x + u * dx, first.y + u * dy);
    final x = tip.x - base.x;
    final y = tip.y - base.y;
    if (x * x + y * y < 4) return null;
    return TongueLandmarks(base: base, tip: tip, confirmed: false);
  }

  static TongueGrid grid(TongueMasks masks, TongueLandmarks landmarks) {
    final b = landmarks.base;
    final dx = landmarks.tip.x - b.x;
    final dy = landmarks.tip.y - b.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (!length.isFinite || length < 2.0) {
      throw ArgumentError('Hai mốc phải khác nhau');
    }
    if (!b.x.isFinite ||
        !b.y.isFinite ||
        !landmarks.tip.x.isFinite ||
        !landmarks.tip.y.isFinite ||
        b.x < 0 ||
        b.x >= masks.width ||
        b.y < 0 ||
        b.y >= masks.height ||
        landmarks.tip.x < 0 ||
        landmarks.tip.x >= masks.width ||
        landmarks.tip.y < 0 ||
        landmarks.tip.y >= masks.height) {
      throw ArgumentError('Mốc nằm ngoài phạm vi ảnh');
    }

    final w = masks.width;
    final labels = masks.labels;
    final ax = dx / length;
    final ay = dy / length;

    var start = landmarks.useVisibleLimits ? double.infinity : 0.0;
    var end = landmarks.useVisibleLimits ? double.negativeInfinity : length;
    var left = double.infinity;
    var right = double.negativeInfinity;
    for (var i = 0; i < labels.length; i++) {
      if (labels[i] == 0) continue;
      final x = (i % w) - b.x;
      final y = (i ~/ w) - b.y;
      final t = x * ax + y * ay;
      if (landmarks.useVisibleLimits) {
        start = math.min(start, t);
        end = math.max(end, t);
      } else if (t < -1e-7 || t > length + 1e-7) {
        continue;
      }
      final side = x * ay - y * ax;
      left = math.min(left, side);
      right = math.max(right, side);
    }
    if (end <= start || right <= left) {
      throw ArgumentError('Không đủ diện tích lưỡi giữa hai mốc.');
    }
    return TongueGrid(
      base: b,
      ax: ax,
      ay: ay,
      start: start,
      end: end,
      left: left,
      right: right,
    );
  }

  static PartitionResult partition(
    TongueMasks masks,
    TongueLandmarks landmarks,
  ) {
    if (!landmarks.confirmed) {
      throw ArgumentError('Cần xác nhận mốc gốc và đầu lưỡi');
    }
    final frame = grid(masks, landmarks);
    final w = masks.width;
    final labels = masks.labels;
    final b = frame.base;
    final ax = frame.ax;
    final ay = frame.ay;
    final firstCut = frame.columnEdge(1);
    final secondCut = frame.columnEdge(2);
    final regions = Uint8List(labels.length);
    final totals = Int32List(6);
    final coated = Int32List(6);
    final tMid = frame.middle;
    // The separate image score still samples the posterior third.
    final posteriorEnd = frame.start + (frame.end - frame.start) / 3;
    var posteriorTongue = 0;
    var posteriorCoating = 0;

    for (var i = 0; i < labels.length; i++) {
      final cls = labels[i];
      if (cls > 0) {
        final px = (i % w) - b.x;
        final py = (i ~/ w) - b.y;
        final t = px * ax + py * ay;
        if (!frame.includes(t)) continue;
        if (t < posteriorEnd) {
          posteriorTongue++;
          if (cls == 2) posteriorCoating++;
        }
        final side = px * ay - py * ax;
        final column = side >= secondCut ? 2 : (side >= firstCut ? 1 : 0);
        final region = column + (t >= tMid ? 3 : 0);
        regions[i] = region + 1;
        totals[region]++;
        if (cls == 2) coated[region]++;
      }
    }

    var totalTongue = 0;
    var totalCoating = 0;
    for (var r = 0; r < 6; r++) {
      if (totals[r] <= 0) {
        throw ArgumentError(
          'Một vùng A–F rỗng; cần chỉnh lại mốc hoặc chụp lại',
        );
      }
      totalTongue += totals[r];
      totalCoating += coated[r];
    }

    final coverage = List<RegionCoverage>.generate(
      6,
      (idx) => RegionCoverage(
        name: _regionNames[idx],
        tonguePixels: totals[idx],
        coatingPixels: coated[idx],
      ),
      growable: false,
    );

    // Tổng đếm theo pixel, tuyệt đối không average() sáu phần trăm.
    return PartitionResult(
      grid: frame,
      regions: regions,
      coverage: coverage,
      total: RegionCoverage(
        name: 'Total',
        tonguePixels: totalTongue,
        coatingPixels: totalCoating,
      ),
      posteriorCoveragePercent: posteriorTongue == 0
          ? null
          : 100 * posteriorCoating / posteriorTongue,
    );
  }

  static PixelBox? bounds(TongueMasks masks) {
    var left = masks.width;
    var top = masks.height;
    var right = 0;
    var bottom = 0;
    for (var i = 0; i < masks.labels.length; i++) {
      if (masks.labels[i] == 0) continue;
      final x = i % masks.width;
      final y = i ~/ masks.width;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + 1);
      bottom = math.max(bottom, y + 1);
    }
    if (left >= right || top >= bottom) return null;
    return PixelBox(left: left, top: top, right: right, bottom: bottom);
  }

  /// Largest connected component + fill enclosed holes as tongue body (not coating).
  static TongueMasks clean(TongueMasks masks, {PixelBox? preferredBox}) {
    final w = masks.width;
    final h = masks.height;
    final n = masks.labels.length;
    final src = masks.labels;
    final seen = Uint8List(n);
    final queue = Int32List(n);
    var best = Int32List(0);
    var bestOverlap = 0;

    for (var start = 0; start < n; start++) {
      if (seen[start] == 0 && src[start] > 0) {
        var head = 0;
        var tail = 1;
        queue[0] = start;
        seen[start] = 1;
        while (head < tail) {
          final cur = queue[head++];
          final cx = cur % w;
          final cy = cur ~/ w;
          for (var oy = -1; oy <= 1; oy++) {
            final ny = cy + oy;
            if (ny < 0 || ny >= h) continue;
            final row = ny * w;
            for (var ox = -1; ox <= 1; ox++) {
              if (ox == 0 && oy == 0) continue;
              final nx = cx + ox;
              if (nx < 0 || nx >= w) continue;
              final j = row + nx;
              if (seen[j] == 0 && src[j] > 0) {
                seen[j] = 1;
                queue[tail++] = j;
              }
            }
          }
        }
        var overlap = 0;
        if (preferredBox != null) {
          for (var i = 0; i < tail; i++) {
            final x = queue[i] % w;
            final y = queue[i] ~/ w;
            if (x >= preferredBox.left &&
                x < preferredBox.right &&
                y >= preferredBox.top &&
                y < preferredBox.bottom) {
              overlap++;
            }
          }
        }
        if (overlap > bestOverlap ||
            (overlap == bestOverlap && tail > best.length)) {
          best = Int32List.fromList(queue.sublist(0, tail));
          bestOverlap = overlap;
        }
      }
    }

    if (best.isEmpty) {
      throw ArgumentError('Không có vùng lưỡi hợp lệ');
    }

    final labels = Uint8List(n);
    for (var i = 0; i < best.length; i++) {
      final idx = best[i];
      labels[idx] = src[idx];
    }

    final outside = Uint8List(n);
    var head = 0;
    var tail = 0;

    void add(int idx) {
      if (outside[idx] == 0 && labels[idx] == 0) {
        outside[idx] = 1;
        queue[tail++] = idx;
      }
    }

    for (var x = 0; x < w; x++) {
      add(x);
      add((h - 1) * w + x);
    }
    for (var y = 0; y < h; y++) {
      add(y * w);
      add(y * w + (w - 1));
    }

    while (head < tail) {
      final i = queue[head++];
      final x = i % w;
      final y = i ~/ w;
      if (x > 0) add(i - 1);
      if (x < w - 1) add(i + 1);
      if (y > 0) add(i - w);
      if (y < h - 1) add(i + w);
    }

    for (var i = 0; i < n; i++) {
      if (labels[i] == 0 && outside[i] == 0) {
        labels[i] = 1;
      }
    }

    return TongueMasks(width: w, height: h, labels: labels);
  }
}
