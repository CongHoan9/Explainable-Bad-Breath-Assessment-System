import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';

import '../kieu_du_lieu_thi_giac.dart';
import 'dieu_kien_tu_chup.dart';

/// Trong lúc AI chạy, chỉ giữ khung mới nhất cùng thời điểm nhận thực tế.
class LatestScanFrame<T> {
  ({T frame, Duration received})? _pending;

  void offer(T frame, Duration received) {
    _pending = (frame: frame, received: received);
  }

  void clear() => _pending = null;

  ({T frame, Duration received})? take(Duration now) {
    final next = _pending;
    clear();
    if (next == null) return null;
    final age = now - next.received;
    return age.isNegative || age > LiveTongueGate.captureTarget ? null : next;
  }
}

/// Lấy mẫu khung hình camera và xoay theo hướng cảm biến.
/// Ảnh JPEG dùng hệ tọa độ riêng của ảnh.
RgbImage decodeLiveTongueFrame(
  CameraImage frame, {
  required int rotation,
  LiveScanMode mode = LiveScanMode.standard,
}) {
  final format = frame.format.group;
  final bgra = format == ImageFormatGroup.bgra8888 && frame.planes.length == 1;
  final yuv = format == ImageFormatGroup.yuv420 && frame.planes.length == 3;
  if (!bgra && !yuv) throw UnsupportedError('Unsupported camera stream format');

  final turns = (rotation ~/ 90) % 4;
  final sourceWidth = frame.width;
  final sourceHeight = frame.height;
  final orientedWidth = turns.isOdd ? sourceHeight : sourceWidth;
  final orientedHeight = turns.isOdd ? sourceWidth : sourceHeight;
  final scale = math.min(
    1.0,
    mode.maxSide / math.max(orientedWidth, orientedHeight),
  );
  final width = math.max(1, (orientedWidth * scale).round());
  final height = math.max(1, (orientedHeight * scale).round());
  final pixels = Int32List(width * height);
  final first = frame.planes[0];
  final u = yuv ? frame.planes[1] : null;
  final v = yuv ? frame.planes[2] : null;
  for (var y = 0; y < height; y++) {
    final py = y * orientedHeight ~/ height;
    for (var x = 0; x < width; x++) {
      final px = x * orientedWidth ~/ width;
      final (sx, sy) = switch (turns) {
        1 => (py, sourceHeight - 1 - px),
        2 => (sourceWidth - 1 - px, sourceHeight - 1 - py),
        3 => (sourceWidth - 1 - py, px),
        _ => (px, py),
      };
      final (int r, int g, int b) rgb;
      if (bgra) {
        final i = sy * first.bytesPerRow + sx * 4;
        rgb = (first.bytes[i + 2], first.bytes[i + 1], first.bytes[i]);
      } else {
        final lum = first.bytes[sy * first.bytesPerRow + sx] - 16;
        final cb =
            u!.bytes[(sy ~/ 2) * u.bytesPerRow +
                (sx ~/ 2) * (u.bytesPerPixel ?? 1)] -
            128;
        final cr =
            v!.bytes[(sy ~/ 2) * v.bytesPerRow +
                (sx ~/ 2) * (v.bytesPerPixel ?? 1)] -
            128;
        rgb = (
          ((298 * lum + 409 * cr + 128) >> 8).clamp(0, 255),
          ((298 * lum - 100 * cb - 208 * cr + 128) >> 8).clamp(0, 255),
          ((298 * lum + 516 * cb + 128) >> 8).clamp(0, 255),
        );
      }
      final (r, g, b) = rgb;
      pixels[y * width + x] = 0xFF000000 | (r << 16) | (g << 8) | b;
    }
  }
  return RgbImage(width: width, height: height, pixels: pixels);
}

/// Căn giữa và phủ kín khung như phần xem trước camera.
Rect liveTongueBox(
  Detection detection,
  Size image,
  Size viewport, {
  required bool mirror,
}) {
  final box = detection.box;
  final scale = math.max(
    viewport.width / image.width,
    viewport.height / image.height,
  );
  final dx = (viewport.width - image.width * scale) / 2;
  final dy = (viewport.height - image.height * scale) / 2;
  final left = mirror ? image.width - box.right : box.left;
  final right = mirror ? image.width - box.left : box.right;
  return Rect.fromLTRB(
    dx + left * scale,
    dy + box.top * scale,
    dx + right * scale,
    dy + box.bottom * scale,
  );
}

Rect liveTongueGuide(Size viewport) => Rect.fromCenter(
  center: viewport.center(Offset.zero),
  width: math.min(264, viewport.width * .86),
  height: math.min(328, viewport.height * .84),
);
