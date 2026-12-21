import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';

import 'bo_chuyen_doi_mo_hinh_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';

/// Lấy mẫu khung hình camera và xoay theo hướng cảm biến.
/// Ảnh JPEG dùng hệ tọa độ riêng của ảnh.
RgbImage decodeLiveTongueFrame(CameraImage frame, {required int rotation}) {
  final format = frame.format.group;
  final bgra = format == ImageFormatGroup.bgra8888 && frame.planes.length == 1;
  final yuv = format == ImageFormatGroup.yuv420 && frame.planes.length == 3;
  if (!bgra && !yuv) throw UnsupportedError('Unsupported camera stream format');

  final turns = (rotation ~/ 90) % 4;
  final sourceWidth = frame.width;
  final sourceHeight = frame.height;
  final orientedWidth = turns.isOdd ? sourceHeight : sourceWidth;
  final orientedHeight = turns.isOdd ? sourceWidth : sourceHeight;
  final scale = math.min(1.0, 384 / math.max(orientedWidth, orientedHeight));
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

enum LiveTongueStatus {
  searching,
  align,
  closer,
  farther,
  moving,
  dark,
  bright,
  glare,
  blurry,
  steady,
  capture,
}

/// Kiểm tra phần giữa bề mặt lưỡi để hạn chế ảnh hưởng của nền.
LiveTongueStatus? livePhotoIssue(RgbImage frame, PixelBox box) {
  final left = (box.left + box.width ~/ 6).clamp(0, frame.width);
  final top = (box.top + box.height ~/ 6).clamp(0, frame.height);
  final w = (box.right - box.width ~/ 6).clamp(left, frame.width) - left;
  final h = (box.bottom - box.height ~/ 6).clamp(top, frame.height) - top;
  if (w < 16 || h < 16) return LiveTongueStatus.closer;
  final pixels = Int32List(w * h);
  for (var y = 0; y < h; y++) {
    pixels.setRange(
      y * w,
      (y + 1) * w,
      frame.pixels,
      (top + y) * frame.width + left,
    );
  }
  final f = TechnicalPhotoQuality.features(
    RgbImage(width: w, height: h, pixels: pixels),
  );
  if (f['dark_fraction']! > TechnicalPhotoQuality.maxDarkFraction) {
    return LiveTongueStatus.dark;
  }
  if (f['bright_fraction']! > TechnicalPhotoQuality.maxBrightFraction) {
    return LiveTongueStatus.bright;
  }
  if (f['highlight_fraction']! > TechnicalPhotoQuality.maxHighlightFraction) {
    return LiveTongueStatus.glare;
  }
  if (f['blur_laplacian']! < TechnicalPhotoQuality.minSharpness) {
    return LiveTongueStatus.blurry;
  }
  return null;
}

/// Cho tự chụp khi khung lưỡi ổn định ít nhất 500 ms qua ít nhất 4 mẫu.
class LiveTongueGate {
  static const minimumConfidence = .80;
  static const holdDuration = Duration(milliseconds: 500);
  static const _minimumSamples = 4;
  static const maxSampleGap = Duration(milliseconds: 950);
  Rect? _anchor;
  Duration? _since;
  Duration? _last;
  int _samples = 0;

  double get progress => _since == null
      ? 0.0
      : math
            .min(
              (_last! - _since!).inMicroseconds / holdDuration.inMicroseconds,
              (_samples - 1) / (_minimumSamples - 1),
            )
            .clamp(0.0, 1.0);

  // Chia thời gian còn lại cho các mẫu cần kiểm tra, kể cả khi camera trả khung trễ.
  Duration get nextStableScan {
    final remaining = _since! + holdDuration - _last!;
    if (remaining <= Duration.zero) return _last!;
    return _last! + remaining ~/ math.max(1, _minimumSamples - _samples);
  }

  void reset() {
    _anchor = null;
    _since = null;
    _last = null;
    _samples = 0;
  }

  LiveTongueStatus check(
    Rect? box,
    Rect guide,
    double confidence,
    Duration time,
  ) {
    final framingIssue = _framingIssue(box, guide, confidence);
    if (framingIssue != null) {
      reset();
      return framingIssue;
    }
    final detectedBox = box!;

    final anchor = _anchor;
    final stale = _last == null || time - _last! > maxSampleGap;
    final moved = !stale && anchor != null && _iou(anchor, detectedBox) < .76;
    if (anchor == null || stale || moved) {
      _anchor = detectedBox;
      _since = time;
      _samples = 0;
    }
    _last = time;
    _samples++;
    if (moved) return LiveTongueStatus.moving;
    return progress >= 1 ? LiveTongueStatus.capture : LiveTongueStatus.steady;
  }

  LiveTongueStatus confirmSurface(Rect? box, Rect guide, double confidence) {
    final status =
        _framingIssue(box, guide, confidence) ?? LiveTongueStatus.capture;
    if (status != LiveTongueStatus.capture) reset();
    return status;
  }

  bool fitsGuide(Rect box, Rect guide, double confidence) =>
      _framingIssue(box, guide, confidence) == null;

  LiveTongueStatus? _framingIssue(Rect? box, Rect guide, double confidence) {
    if (box == null ||
        box.isEmpty ||
        !box.isFinite ||
        !confidence.isFinite ||
        confidence < minimumConfidence) {
      return LiveTongueStatus.searching;
    }
    if (box.height > guide.height * .90 || box.width > guide.width * .95) {
      return LiveTongueStatus.farther;
    }
    final safe = guide.deflate(5);
    if ((box.center.dx - guide.center.dx).abs() > guide.width * .10 ||
        (box.center.dy - guide.center.dy).abs() > guide.height * .10 ||
        !safe.contains(box.topLeft) ||
        !safe.contains(box.bottomRight)) {
      return LiveTongueStatus.align;
    }
    if (box.height < guide.height * .60 || box.width < guide.width * .26) {
      return LiveTongueStatus.closer;
    }
    return null;
  }

  double _iou(Rect a, Rect b) {
    final intersection = a.intersect(b);
    if (intersection.isEmpty) return 0;
    final shared = intersection.width * intersection.height;
    return shared / (a.width * a.height + b.width * b.height - shared);
  }
}
