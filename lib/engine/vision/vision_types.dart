import 'dart:math' as math;
import 'dart:typed_data';

/// CPU image at the decoded photo resolution (flat 1D ARGB8888 Int32List),
/// never the letterboxed model input.
class RgbImage {
  final int width;
  final int height;
  final Int32List pixels;

  RgbImage({required this.width, required this.height, required this.pixels}) {
    if (width <= 0 || height <= 0 || width * height != pixels.length) {
      throw ArgumentError(
        'RgbImage dimensions mismatch: ${width}x$height vs ${pixels.length}',
      );
    }
  }
}

class PixelPoint {
  final double x;
  final double y;

  const PixelPoint(this.x, this.y);
}

class TongueLandmarks {
  final PixelPoint base;
  final PixelPoint tip;
  final bool confirmed;

  /// Automatic axis hints set the direction only. Explicit marks bound the ROI.
  final bool useVisibleLimits;

  const TongueLandmarks({
    required this.base,
    required this.tip,
    required this.confirmed,
    this.useVisibleLimits = false,
  });

  TongueLandmarks copyWith({
    PixelPoint? base,
    PixelPoint? tip,
    bool? confirmed,
  }) {
    return TongueLandmarks(
      base: base ?? this.base,
      tip: tip ?? this.tip,
      confirmed: confirmed ?? this.confirmed,
      useVisibleLimits: useVisibleLimits,
    );
  }
}

class PixelBox {
  final int left;
  final int top;
  final int right;
  final int bottom;

  const PixelBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  @pragma('vm:prefer-inline')
  int get width => right - left;

  @pragma('vm:prefer-inline')
  int get height => bottom - top;

  double iou(PixelBox other) {
    final overlapWidth = math.max(
      0,
      math.min(right, other.right) - math.max(left, other.left),
    );
    final overlapHeight = math.max(
      0,
      math.min(bottom, other.bottom) - math.max(top, other.top),
    );
    final overlap = overlapWidth * overlapHeight;
    final union = width * height + other.width * other.height - overlap;
    return union > 0 ? overlap / union : 0;
  }
}

class TensorData {
  final Float32List values;
  final Int32List shape;

  const TensorData({required this.values, required this.shape});
}

abstract class TensorRunner {
  Future<TensorData> run(Float32List values, Int32List shape);
  void close() {}
}

class Detection {
  final PixelBox box;
  final double confidence;

  const Detection({required this.box, required this.confidence});
}

enum QualityDecision { accept, reject, uncertain }

class QualityResult {
  final QualityDecision decision;
  final List<String> reasons;
  final List<double> probabilities;

  const QualityResult({
    required this.decision,
    required this.reasons,
    this.probabilities = const <double>[],
  });
}

enum AnalysisStatus {
  accepted,
  rejected,
  uncertain,
  needsLandmarks,
  modelsUnavailable,
  error,
}

/// Flat 1D class mask: 0 = background, 1 = tongue_body, 2 = coating.
class TongueMasks {
  final int width;
  final int height;
  final Uint8List labels;

  TongueMasks({
    required this.width,
    required this.height,
    required this.labels,
  }) {
    if (width <= 0 || height <= 0 || labels.length != width * height) {
      throw ArgumentError(
        'TongueMasks dimensions mismatch: ${width}x$height vs ${labels.length}',
      );
    }
    for (var i = 0; i < labels.length; i++) {
      if (labels[i] > 2) {
        throw ArgumentError('Invalid mask class label ${labels[i]} at $i');
      }
    }
  }

  Uint8List tongueMask() {
    final out = Uint8List(labels.length);
    for (var i = 0; i < labels.length; i++) {
      out[i] = labels[i] > 0 ? 1 : 0;
    }
    return out;
  }

  Uint8List coatingMask() {
    final out = Uint8List(labels.length);
    for (var i = 0; i < labels.length; i++) {
      out[i] = labels[i] == 2 ? 1 : 0;
    }
    return out;
  }
}

class RegionCoverage {
  final String name;
  final int tonguePixels;
  final int coatingPixels;

  RegionCoverage({
    required this.name,
    required this.tonguePixels,
    required this.coatingPixels,
  }) {
    if (tonguePixels <= 0 ||
        coatingPixels < 0 ||
        coatingPixels > tonguePixels) {
      throw ArgumentError(
        'Invalid RegionCoverage($name): coating=$coatingPixels, tongue=$tonguePixels',
      );
    }
  }

  @pragma('vm:prefer-inline')
  double get coveragePercent => (100.0 * coatingPixels) / tonguePixels;
}

/// Oriented rectangle in source pixels. The transverse direction points
/// right when the tongue tip points down.
class TongueGrid {
  final PixelPoint base;
  final double ax, ay, start, end, left, right;
  const TongueGrid({
    required this.base,
    required this.ax,
    required this.ay,
    required this.start,
    required this.end,
    required this.left,
    required this.right,
  });

  double get middle => (start + end) / 2;
  double columnEdge(int column) => left + (right - left) * column / 3;
  PixelPoint point(double t, double side) =>
      PixelPoint(base.x + t * ax + side * ay, base.y + t * ay - side * ax);

  bool includes(double t) => t >= start - 1e-7 && t <= end + 1e-7;
}

class PartitionResult {
  final TongueGrid? grid;
  final Uint8List regions;
  final List<RegionCoverage> coverage;
  final RegionCoverage total;
  final double? posteriorCoveragePercent;

  const PartitionResult({
    this.grid,
    required this.regions,
    required this.coverage,
    required this.total,
    this.posteriorCoveragePercent,
  });
}

class TongueAnalysis {
  final AnalysisStatus status;
  final String message;
  final Detection? detection;
  final QualityResult? quality;
  final TongueMasks? masks;
  final PartitionResult? partition;
  final TongueLandmarks? landmarks;
  final String modelReference;
  final Map<String, double> timingsMs;

  const TongueAnalysis({
    required this.status,
    required this.message,
    this.detection,
    this.quality,
    this.masks,
    this.partition,
    this.landmarks,
    this.modelReference = 'confirmed_only',
    this.timingsMs = const <String, double>{},
  });

  TongueAnalysis copyWith({
    AnalysisStatus? status,
    String? message,
    Detection? detection,
    QualityResult? quality,
    TongueMasks? masks,
    PartitionResult? partition,
    bool clearPartition = false,
    TongueLandmarks? landmarks,
    bool clearLandmarks = false,
    String? modelReference,
    Map<String, double>? timingsMs,
  }) {
    return TongueAnalysis(
      status: status ?? this.status,
      message: message ?? this.message,
      detection: detection ?? this.detection,
      quality: quality ?? this.quality,
      masks: masks ?? this.masks,
      partition: clearPartition ? null : (partition ?? this.partition),
      landmarks: clearLandmarks ? null : (landmarks ?? this.landmarks),
      modelReference: modelReference ?? this.modelReference,
      timingsMs: timingsMs ?? this.timingsMs,
    );
  }
}

abstract class TongueDetector {
  Future<Detection?> detect(RgbImage image);
  void close() {}
}

abstract class TongueImageQuality {
  Future<QualityResult> assess(RgbImage image);
  void close() {}
}

abstract class TongueSegmenter {
  Future<TongueMasks> segment(RgbImage image);
  void close() {}
}
