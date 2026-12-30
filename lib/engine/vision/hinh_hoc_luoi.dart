import 'dart:math' as math;
import 'dart:typed_data';

import 'chia_vung_luoi/luoi_sau_vung.dart';
import 'do_phu_reu/do_phu_theo_vung.dart';
import 'kieu_du_lieu_thi_giac.dart';

/// Chia lưỡi theo trục cuống–chóp. A–C ở nửa sau, D–F ở nửa trước.
class TongueGeometry {
  const TongueGeometry._();

  static TongueLandmarks? fromPosteriorLine(
    PixelPoint first,
    PixelPoint second,
    PixelPoint tip,
  ) => TongueGridBuilder.fromPosteriorLine(first, second, tip);

  static TongueGrid grid(TongueMasks masks, TongueLandmarks landmarks) =>
      TongueGridBuilder.grid(masks, landmarks);

  static PartitionResult partition(
    TongueMasks masks,
    TongueLandmarks landmarks,
  ) => TongueCoverage.partition(masks, landmarks);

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

  /// Giữ vùng liền khối khớp khung nhất và lấp lỗ bên trong bằng nhãn mô lưỡi.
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
