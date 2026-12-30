import 'dart:math' as math;

import '../kieu_du_lieu_thi_giac.dart';

/// Dựng hệ tọa độ theo trục lưỡi để chia hai hàng, ba cột.
abstract final class TongueGridBuilder {
  /// Chiếu chóp lên đường nối hai đầu rãnh để dựng trục vuông góc.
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
}
