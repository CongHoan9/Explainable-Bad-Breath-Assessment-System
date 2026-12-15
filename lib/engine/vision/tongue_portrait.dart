import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../model/questionnaire_models.dart';
import 'vision_types.dart';

/// One rigid transform for the photo, coating, guides and inverse touch mapping.
/// Coordinates are in decoded source pixels until the final normalization.
class TonguePortrait {
  final int sourceWidth, sourceHeight, width, height;
  final double angle;
  late final double _cos = math.cos(angle);
  late final double _sin = math.sin(angle);

  TonguePortrait._(
    this.sourceWidth,
    this.sourceHeight,
    this.width,
    this.height,
    this.angle,
  );

  factory TonguePortrait.along(int width, int height, TongueLandmarks axis) {
    final dx = axis.tip.x - axis.base.x;
    final dy = axis.tip.y - axis.base.y;
    if (!dx.isFinite || !dy.isFinite || dx * dx + dy * dy < 4) {
      throw ArgumentError('Cần hai mốc cuống và đầu lưỡi khác nhau.');
    }
    return TonguePortrait.rotate(width, height, math.atan2(dx, dy));
  }

  factory TonguePortrait.rotate(
    int w,
    int h,
    double radians, {
    bool portrait = true,
  }) {
    if (!radians.isFinite || w <= 0 || h <= 0) {
      throw ArgumentError('Kích thước hoặc góc xoay không hợp lệ.');
    }
    final angle = radians.abs() < 1e-9 ? 0.0 : radians;
    final c = math.cos(angle).abs(), s = math.sin(angle).abs();
    final width = (w * c + h * s - 1e-8).ceil();
    final rotatedHeight = (h * c + w * s - 1e-8).ceil();
    // Add a border rather than stretching the tongue or clipping either side.
    final height = portrait
        ? math.max(rotatedHeight, (width * 1.12).ceil())
        : rotatedHeight;
    return TonguePortrait._(w, h, width, height, angle);
  }

  static TonguePortrait? fromHistory(
    ui.Image source,
    TongueSegmentationModelOutput? output,
  ) {
    final frame = output?.gridFrame ?? const <NormalizedPoint>[];
    final centers = output?.regionCentroids;
    final lines = output?.dividerPolylines;
    NormalizedPoint? a, b;
    if (frame.length == 4) {
      a = frame.first;
      b = frame.last;
    } else if (lines != null && lines.isNotEmpty && lines.first.length >= 2) {
      a = lines.first.first;
      b = lines.first.last;
    } else if (centers != null) {
      for (final pair in const ['BE', 'AD', 'CF']) {
        a = centers[pair[0]];
        b = centers[pair[1]];
        if (a != null && b != null) break;
      }
    }
    if (a == null || b == null) return null;
    final dx = (b.x - a.x) * source.width, dy = (b.y - a.y) * source.height;
    if (!dx.isFinite || !dy.isFinite || dx * dx + dy * dy < 4) return null;
    return TonguePortrait.rotate(
      source.width,
      source.height,
      math.atan2(dx, dy),
    );
  }

  bool get unchanged =>
      angle == 0 && sourceWidth == width && sourceHeight == height;
  NormalizedPoint project(PixelPoint p) {
    final x = p.x - sourceWidth / 2, y = p.y - sourceHeight / 2;
    return NormalizedPoint(
      .5 + (x * _cos - y * _sin) / width,
      .5 + (x * _sin + y * _cos) / height,
    );
  }

  NormalizedPoint point(NormalizedPoint p) =>
      project(PixelPoint(p.x * sourceWidth, p.y * sourceHeight));

  PixelPoint inverse(NormalizedPoint p) {
    final x = (p.x - .5) * width, y = (p.y - .5) * height;
    return PixelPoint(
      sourceWidth / 2 + x * _cos + y * _sin,
      sourceHeight / 2 - x * _sin + y * _cos,
    );
  }

  List<NormalizedPoint> line(List<NormalizedPoint> values) =>
      values.map(point).toList(growable: false);

  ui.Image render(ui.Image source, {bool overlay = false}) {
    if (source.width != sourceWidth || source.height != sourceHeight) {
      throw ArgumentError('Ảnh và lớp phân tích khác kích thước.');
    }
    if (unchanged) return source.clone();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (!overlay) {
      canvas.drawColor(const ui.Color(0xff101820), ui.BlendMode.src);
    }
    canvas
      ..translate(width / 2, height / 2)
      ..rotate(angle)
      ..drawImage(
        source,
        ui.Offset(-sourceWidth / 2, -sourceHeight / 2),
        ui.Paint()..filterQuality = ui.FilterQuality.low,
      );
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  TongueSegmentationModelOutput transform(TongueSegmentationModelOutput input) {
    if (unchanged) return input;
    final contour = line(input.contourPoints);
    final box = input.boundingBox;
    final bounds = contour.isNotEmpty
        ? contour
        : line([
            NormalizedPoint(box.left, box.top),
            NormalizedPoint(box.right, box.top),
            NormalizedPoint(box.right, box.bottom),
            NormalizedPoint(box.left, box.bottom),
          ]);
    final xs = bounds.map((p) => p.x), ys = bounds.map((p) => p.y);
    final svg = StringBuffer();
    for (final p in contour) {
      svg.write(
        '${svg.isEmpty ? 'M' : 'L'}${(p.x * width).toStringAsFixed(2)},${(p.y * height).toStringAsFixed(2)} ',
      );
    }
    if (contour.isNotEmpty) svg.write('Z');
    return TongueSegmentationModelOutput(
      contourPoints: contour,
      svgPath: svg.toString(),
      boundingBox: RectFNormalized(
        left: xs.reduce(math.min),
        top: ys.reduce(math.min),
        right: xs.reduce(math.max),
        bottom: ys.reduce(math.max),
      ),
      gridFrame: line(input.gridFrame),
      dividerPolylines: input.dividerPolylines.map(line).toList(),
      regionCentroids: input.regionCentroids.map(
        (k, v) => MapEntry(k, point(v)),
      ),
      regionOutlines: input.regionOutlines.map(
        (k, v) => MapEntry(k, v.map(line).toList()),
      ),
      regions: input.regions,
      totalScoreWTCI: input.totalScoreWTCI,
      totalCoveragePercent: input.totalCoveragePercent,
      posteriorCoveragePercent: input.posteriorCoveragePercent,
      confidenceScore: input.confidenceScore,
      isExperimentalModel: input.isExperimentalModel,
      timingsMs: input.timingsMs,
      coatingColorEstimate: input.coatingColorEstimate,
    );
  }

  bool upright(List<NormalizedPoint> grid) =>
      height > width &&
      grid.length == 4 &&
      (grid.first.x - grid.last.x).abs() < 1e-7 &&
      (grid[1].x - grid[2].x).abs() < 1e-7 &&
      grid.first.y < grid.last.y &&
      grid[1].y < grid[2].y;
}
