import 'dart:ui';

import '../kieu_du_lieu_thi_giac.dart';

enum LiveScanMode {
  standard(384, .80),
  // Khớp cạnh dài với đầu vào YOLO để tránh thu nhỏ ảnh lần nữa.
  lightweight(320, .70);

  const LiveScanMode(this.maxSide, this.minimumConfidence);
  final int maxSide;
  final double minimumConfidence;
}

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
