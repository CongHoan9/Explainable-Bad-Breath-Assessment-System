import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';

import 'vision_types.dart';

/// Decodes a small sample of the camera frame for the RGB tongue detector.
/// Sensor orientation applies only to live frames. JPEGs keep their photo
/// orientation and use their own coordinates throughout analysis.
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

/// Uses centered cover framing, also used to lay out the camera preview.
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

enum LiveTongueStatus { searching, align, closer, steady, capture }

class LiveTongueGate {
  static const minimumConfidence = .50;
  static const maxSampleGap = Duration(milliseconds: 950);
  Rect? _anchor;
  Duration? _since;
  Duration? _last;
  int _samples = 0;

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
    if (anchor == null ||
        time - _last! > maxSampleGap ||
        _iou(anchor, detectedBox) < .76) {
      _anchor = detectedBox;
      _since = time;
      _samples = 0;
    }
    _last = time;
    _samples++;
    return _samples >= 3 && time - _since! >= const Duration(milliseconds: 450)
        ? LiveTongueStatus.capture
        : LiveTongueStatus.steady;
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
    final safe = guide.deflate(5);
    if (!safe.contains(box.topLeft) || !safe.contains(box.bottomRight)) {
      return LiveTongueStatus.align;
    }
    if (box.height < guide.height * .54 || box.width < guide.width * .26) {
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
