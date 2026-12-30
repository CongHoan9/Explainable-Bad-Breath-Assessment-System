import 'dart:typed_data';

import '../chat_luong_anh/chi_so_ky_thuat.dart';
import '../kieu_du_lieu_thi_giac.dart';
import 'dieu_kien_tu_chup.dart';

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
