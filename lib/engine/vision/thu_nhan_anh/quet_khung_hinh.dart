import 'dart:ui';

import '../kieu_du_lieu_thi_giac.dart';
import 'dieu_kien_tu_chup.dart';
import 'khung_hinh_camera.dart';
import 'kiem_tra_khung_hinh.dart';

typedef LiveScanResult = ({
  LiveTongueStatus status,
  Rect? box,
  bool hasCandidate,
  Duration? captureSince,
});

/// Mỗi phiên camera có một bộ quét và một mốc ổn định riêng.
class LiveTongueScanner {
  LiveTongueScanner({
    required this.detect,
    required this.confirm,
    required this.elapsed,
  });

  final Future<Detection?> Function(
    RgbImage image, {
    bool Function(Detection)? preferred,
  })
  detect;
  final Future<Detection?> Function(RgbImage image, Detection detection)
  confirm;
  final Duration Function() elapsed;
  final _gate = LiveTongueGate();

  LiveScanMode get mode => _gate.mode;
  double get progress => _gate.progress;
  void reset() => _gate.reset();

  /// Trả về null nếu phiên quét đã đổi hoặc kết quả xác nhận đã quá hạn.
  Future<LiveScanResult?> scan(
    RgbImage image, {
    required Size viewport,
    required bool mirror,
    required Duration received,
    required Duration started,
    required bool Function() isCurrent,
  }) async {
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    Rect project(Detection result) =>
        liveTongueBox(result, imageSize, viewport, mirror: mirror);
    final guide = liveTongueGuide(viewport);

    // Nếu còn khung tham chiếu, thử xác nhận trên ảnh mới trước khi chạy lại YOLO.
    final reference = _gate.takeReference(received, imageSize, viewport);
    Detection? verifiedSurface;
    if (reference != null) {
      final surface = await confirm(image, reference);
      if (!isCurrent()) return null;
      if (surface != null && _gate.matchesAnchor(project(surface))) {
        verifiedSurface = surface;
      }
    }
    final detection =
        verifiedSurface ??
        await detect(
          image,
          preferred: (candidate) =>
              _gate.fitsGuide(project(candidate), guide, candidate.confidence),
        );
    if (!isCurrent()) return null;
    final detectionTime = elapsed() - started;
    final confidence = detection?.confidence ?? 0;
    var box = detection == null ? null : project(detection);
    var status = _gate.check(box, guide, confidence, received);
    if (status == LiveTongueStatus.searching) box = null;

    if (detection != null &&
        (status == LiveTongueStatus.steady ||
            status == LiveTongueStatus.capture)) {
      final issue = livePhotoIssue(image, detection.box);
      if (issue != null) {
        status = issue;
        _gate.reset();
      } else if (status == LiveTongueStatus.steady) {
        _gate.rememberDetection(detection, imageSize, viewport);
      } else {
        final surface = verifiedSurface ?? await confirm(image, detection);
        if (!isCurrent()) return null;
        if (elapsed() - received > LiveTongueGate.maxSampleGap) {
          _gate.reset();
          return null;
        }
        box = surface == null ? null : project(surface);
        status = _gate.confirmSurface(box, guide, confidence);
      }
    }
    if (status != LiveTongueStatus.capture) {
      _gate.recordDetectionTime(detectionTime);
    }
    return (
      status: status,
      box: box,
      hasCandidate: detection != null,
      captureSince: status == LiveTongueStatus.capture
          ? _gate.firstFrame
          : null,
    );
  }
}
