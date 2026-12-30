import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';
import '../chia_vung_luoi/luoi_sau_vung.dart';

/// Đếm điểm ảnh toàn lưỡi, từng vùng A–F và một phần ba phía sau.
abstract final class TongueCoverage {
  static const List<String> _regionNames = <String>[
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
  ];

  static PartitionResult partition(
    TongueMasks masks,
    TongueLandmarks landmarks,
  ) {
    if (!landmarks.confirmed) {
      throw ArgumentError('Cần xác nhận mốc gốc và đầu lưỡi');
    }
    final frame = TongueGridBuilder.grid(masks, landmarks);
    final w = masks.width;
    final labels = masks.labels;
    final b = frame.base;
    final ax = frame.ax;
    final ay = frame.ay;
    final firstCut = frame.columnEdge(1);
    final secondCut = frame.columnEdge(2);
    final regions = Uint8List(labels.length);
    final totals = Int32List(6);
    final coated = Int32List(6);
    final tMid = frame.middle;
    // Điểm ảnh chỉ xét một phần ba sau lưỡi, hẹp hơn hàng A–C.
    final posteriorEnd = frame.start + (frame.end - frame.start) / 3;
    var posteriorTongue = 0;
    var posteriorCoating = 0;

    for (var i = 0; i < labels.length; i++) {
      final cls = labels[i];
      if (cls > 0) {
        final px = (i % w) - b.x;
        final py = (i ~/ w) - b.y;
        final t = px * ax + py * ay;
        if (!frame.includes(t)) continue;
        if (t < posteriorEnd) {
          posteriorTongue++;
          if (cls == 2) posteriorCoating++;
        }
        final side = px * ay - py * ax;
        final column = side >= secondCut ? 2 : (side >= firstCut ? 1 : 0);
        final region = column + (t >= tMid ? 3 : 0);
        regions[i] = region + 1;
        totals[region]++;
        if (cls == 2) coated[region]++;
      }
    }

    var totalTongue = 0;
    var totalCoating = 0;
    for (var r = 0; r < 6; r++) {
      if (totals[r] <= 0) {
        throw ArgumentError(
          'Một vùng A–F rỗng; cần chỉnh lại mốc hoặc chụp lại',
        );
      }
      totalTongue += totals[r];
      totalCoating += coated[r];
    }

    final coverage = List<RegionCoverage>.generate(
      6,
      (idx) => RegionCoverage(
        name: _regionNames[idx],
        tonguePixels: totals[idx],
        coatingPixels: coated[idx],
      ),
      growable: false,
    );

    // Tính độ phủ chung theo diện tích thực của từng vùng.
    return PartitionResult(
      grid: frame,
      regions: regions,
      coverage: coverage,
      total: RegionCoverage(
        name: 'Total',
        tonguePixels: totalTongue,
        coatingPixels: totalCoating,
      ),
      posteriorCoveragePercent: posteriorTongue == 0
          ? null
          : 100 * posteriorCoating / posteriorTongue,
    );
  }
}
