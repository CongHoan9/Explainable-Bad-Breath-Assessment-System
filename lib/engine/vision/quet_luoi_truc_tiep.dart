import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';

import 'bo_chuyen_doi_mo_hinh_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';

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

enum LiveScanMode {
  standard(384, .80),
  // Khớp cạnh dài với đầu vào YOLO để tránh thu nhỏ ảnh lần nữa.
  lightweight(320, .70);

  const LiveScanMode(this.maxSide, this.minimumConfidence);
  final int maxSide;
  final double minimumConfidence;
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

/// Xác nhận ngay ở khung ổn định thứ hai, không chờ đủ 50 ms.
class LiveTongueGate {
  static const _trackingConfidence = .65;
  static const _maxRecoveryGap = Duration(milliseconds: 500);
  static const _minimumOverlap = .76;
  static const _centerTolerance = .15;
  static const captureTarget = Duration(milliseconds: 50);
  static const maxSampleGap = Duration(milliseconds: 950);
  static const _slowScanLimit = 3;
  int _slowScans = 0;
  LiveScanMode get mode => _slowScans >= _slowScanLimit
      ? LiveScanMode.lightweight
      : LiveScanMode.standard;

  // Đổi từ khung tiếp theo nếu riêng bước phát hiện đã vượt mục tiêu.
  // Giữ chế độ nhẹ đến khi đóng camera, kể cả khi phải căn lại lưỡi.
  void recordDetectionTime(Duration elapsed) {
    if (mode == LiveScanMode.lightweight) return;
    _slowScans = elapsed > captureTarget ? _slowScans + 1 : 0;
  }

  Rect? _anchor;
  Duration? _firstFrame;
  Duration? get firstFrame => _firstFrame;
  ({Detection detection, Size image, Size viewport})? _reference;
  bool _stable = false;
  bool _recovering = false;
  bool get recovering => _recovering;

  double get progress => _stable ? 1 : (_anchor == null ? 0 : .5);

  // Chỉ dùng khung YOLO đã qua kiểm tra độ nét và ánh sáng một lần.
  void rememberDetection(Detection detection, Size image, Size viewport) {
    _reference = (detection: detection, image: image, viewport: viewport);
  }

  Detection? takeReference(Duration now, Size image, Size viewport) {
    final reference = _reference;
    _reference = null;
    final start = _firstFrame;
    if (reference == null ||
        start == null ||
        now <= start ||
        now - start > captureTarget ||
        image != reference.image ||
        viewport != reference.viewport) {
      return null;
    }
    return reference.detection;
  }

  bool matchesAnchor(Rect box) =>
      _anchor != null && _iou(_anchor!, box) >= _minimumOverlap;

  void reset() {
    _reference = null;
    _recovering = false;
    _anchor = null;
    _firstFrame = null;
    _stable = false;
  }

  LiveTongueStatus check(
    Rect? box,
    Rect guide,
    double confidence,
    Duration time,
  ) {
    final anchor = _anchor;
    final gap = _firstFrame == null ? null : time - _firstFrame!;
    // Bỏ qua một mẫu yếu ở cùng vị trí, không cộng mẫu này vào tiến độ.
    if (!_recovering &&
        anchor != null &&
        gap != null &&
        gap > Duration.zero &&
        gap <= _maxRecoveryGap &&
        confidence >= _trackingConfidence &&
        confidence < mode.minimumConfidence &&
        box != null &&
        _geometryIssue(box, guide) == null &&
        _iou(anchor, box) >= _minimumOverlap) {
      _recovering = true;
      return LiveTongueStatus.searching;
    }
    final framingIssue = _framingIssue(box, guide, confidence);
    if (framingIssue != null) {
      reset();
      return framingIssue;
    }
    final detectedBox = box!;

    final stale =
        gap == null ||
        gap <= Duration.zero ||
        gap > (_recovering ? _maxRecoveryGap : maxSampleGap);
    _recovering = false;
    if (!stale && anchor != null && !matchesAnchor(detectedBox)) {
      // Mẫu đang di chuyển chưa qua kiểm tra độ nét, không dùng làm mẫu đầu.
      reset();
      return LiveTongueStatus.moving;
    }
    _stable = anchor != null && !stale;
    if (!_stable) {
      _anchor = detectedBox;
      _firstFrame = time;
      return LiveTongueStatus.steady;
    }
    return LiveTongueStatus.capture;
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
        !confidence.isFinite ||
        confidence < mode.minimumConfidence) {
      return LiveTongueStatus.searching;
    }
    return _geometryIssue(box, guide);
  }

  LiveTongueStatus? _geometryIssue(Rect box, Rect guide) {
    if (box.isEmpty || !box.isFinite) return LiveTongueStatus.searching;
    if (box.height > guide.height * .90 || box.width > guide.width * .95) {
      return LiveTongueStatus.farther;
    }
    final safe = guide.deflate(5);
    if ((box.center.dx - guide.center.dx).abs() >
            guide.width * _centerTolerance ||
        (box.center.dy - guide.center.dy).abs() >
            guide.height * _centerTolerance ||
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
