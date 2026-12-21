import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/hinh_hoc_luoi.dart';
import 'package:mobileapp/engine/vision/hien_thi_mat_na_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';

void main() {
  test('Manual V endpoints and tip bound both the grid and counted pixels', () {
    const size = 120;
    final labels = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      final inside = y >= 20 && y <= 99;
      for (var x = inside ? 15 : 0; x < (inside ? 105 : size); x++) {
        labels[y * size + x] = inside ? 1 : 2;
      }
    }
    final masks = TongueMasks(width: size, height: size, labels: labels);
    const a = PixelPoint(25, 20);
    const b = PixelPoint(95, 20);
    const tip = PixelPoint(60, 99);
    for (final ends in [(a, b), (b, a)]) {
      final axis = TongueGeometry.fromPosteriorLine(ends.$1, ends.$2, tip)!;
      final result = TongueGeometry.partition(
        masks,
        axis.copyWith(confirmed: true),
      );
      final guides = TongueMaskVisualizer.extractRegionDividers(
        masks,
        axis,
        partition: result,
      );
      expect(result.total.tonguePixels, 90 * 80);
      expect(result.total.coatingPixels, 0);
      expect(result.coverage.map((r) => r.tonguePixels), everyElement(1200));
      expect(result.regions[19 * size + 60], 0);
      expect(result.regions[100 * size + 60], 0);
      expect(
        TongueMaskVisualizer.renderOverlayRgba(masks, partition: result),
        everyElement(0),
      );
      for (var r = 0; r < 6; r++) {
        final x = 30 + (r % 3) * 30;
        final y = r < 3 ? 59 : 60;
        expect(result.regions[y * size + x], r + 1);
      }
      expect(guides.gridFrame, hasLength(4));
      expect(guides.gridFrame.first.x * size, closeTo(15, 1e-7));
      expect(guides.gridFrame.first.y * size, closeTo(20, 1e-7));
      expect(guides.gridFrame[2].y * size, closeTo(99, 1e-7));
      for (var c = 0; c < 2; c++) {
        final line = guides.dividerPolylines[c];
        expect(line.first.x * size, closeTo(15 + 89 * (c + 1) / 3, 1e-6));
        expect(line.last.x, line.first.x);
        expect(line.first.y * size, closeTo(20, 1e-6));
        expect(line.last.y * size, closeTo(99, 1e-6));
      }
      expect(guides.dividerPolylines.last.first.y * size, closeTo(59.5, 1e-7));
    }
    expect(TongueGeometry.fromPosteriorLine(a, a, tip), isNull);
    expect(
      TongueGeometry.fromPosteriorLine(a, b, const PixelPoint(50, 20)),
      isNull,
    );
    expect(
      TongueGeometry.fromPosteriorLine(a, b, const PixelPoint(110, 90)),
      isNull,
    );
  });

  test('Rotated posterior line stays perpendicular to the long dividers', () {
    final marks = TongueGeometry.fromPosteriorLine(
      const PixelPoint(35, 10),
      const PixelPoint(95, 40),
      const PixelPoint(35, 85),
    )!;
    final m = TongueMasks(
      width: 120,
      height: 120,
      labels: Uint8List(14400)..fillRange(0, 14400, 1),
    );
    final grid = TongueGeometry.grid(m, marks);
    expect(marks.base.x, closeTo(65, 1e-7));
    expect(marks.base.y, closeTo(25, 1e-7));
    expect(60 * grid.ax + 30 * grid.ay, closeTo(0, 1e-7));
    final guides = TongueMaskVisualizer.extractRegionDividers(m, marks);
    for (final line in guides.dividerPolylines.take(2)) {
      expect((line.last.x - line.first.x) * 120, closeTo(-30, 1e-7));
      expect((line.last.y - line.first.y) * 120, closeTo(60, 1e-7));
    }
  });

  test('Automatic hints extend to the full visible dorsal surface', () {
    final mask = TongueMasks(
      width: 90,
      height: 120,
      labels: Uint8List(90 * 120)..fillRange(0, 90 * 120, 1),
    );
    final axis = TongueMaskVisualizer.suggestDefaultLandmarks(mask);
    final result = TongueGeometry.partition(
      mask,
      axis.copyWith(confirmed: true),
    );
    expect(result.total.tonguePixels, 90 * 120);
    expect(result.regions.first, 1);
    expect(result.regions.last, 6);
    expect(result.coverage.map((r) => r.tonguePixels), everyElement(1800));
  });

  test(
    'Image score coverage counts only the third nearest the selected base',
    () {
      const size = 90;
      final labels = Uint8List(size * size);
      for (var y = 0; y < size; y++) {
        for (var x = 15; x < 75; x++) {
          labels[y * size + x] = y < 30 ? 2 : 1;
        }
      }
      final mask = TongueMasks(width: size, height: size, labels: labels);
      const base = PixelPoint(45, 0);
      const tip = PixelPoint(45, 89);
      final forward = TongueGeometry.partition(
        mask,
        const TongueLandmarks(base: base, tip: tip, confirmed: true),
      );
      final reverse = TongueGeometry.partition(
        mask,
        const TongueLandmarks(base: tip, tip: base, confirmed: true),
      );
      expect(forward.total.coveragePercent, closeTo(100 / 3, 1e-8));
      expect(forward.posteriorCoveragePercent, 100);
      expect(reverse.posteriorCoveragePercent, 0);
    },
  );

  test(
    'Surface cleanup follows the selected box in a multi-tongue photograph',
    () {
      const width = 100;
      final labels = Uint8List(width * 100);
      for (var y = 5; y < 95; y++) {
        for (var x = 5; x < 35; x++) {
          labels[y * width + x] = 1;
        }
      }
      for (var y = 20; y < 80; y++) {
        for (var x = 60; x < 85; x++) {
          labels[y * width + x] = 1;
        }
      }
      final selected = TongueGeometry.clean(
        TongueMasks(width: width, height: 100, labels: labels),
        preferredBox: const PixelBox(left: 58, top: 18, right: 87, bottom: 82),
      );
      expect(selected.labels[50 * width + 70], 1);
      expect(selected.labels[50 * width + 20], 0);
    },
  );
  test('Straight grid keeps every surface pixel from base to tip', () {
    const width = 120;
    const height = 180;
    final labels = Uint8List(width * height);
    for (var y = 10; y < 170; y++) {
      final halfWidth = 43 - (y - 10) ~/ 7;
      for (var x = 60 - halfWidth; x <= 60 + halfWidth; x++) {
        labels[y * width + x] = y.isEven ? 2 : 1;
      }
    }
    final masks = TongueMasks(width: width, height: height, labels: labels);
    const axis = TongueLandmarks(
      base: PixelPoint(60, 10),
      tip: PixelPoint(60, 169),
      confirmed: true,
    );
    final partition = TongueGeometry.partition(masks, axis);
    expect(partition.coverage.length, 6);
    for (var i = 0; i < labels.length; i++) {
      expect(partition.regions[i] == 0, labels[i] == 0);
    }
    final dividers = TongueMaskVisualizer.extractRegionDividers(
      masks,
      axis,
      partition: partition,
    );
    expect(dividers.dividerPolylines, hasLength(3));
    for (final vertical in dividers.dividerPolylines.take(2)) {
      for (final point in vertical) {
        expect(point.x, closeTo(vertical.first.x, 1e-8));
      }
    }
    for (final point in dividers.dividerPolylines.last) {
      expect(point.y, closeTo(dividers.dividerPolylines.last.first.y, 1e-8));
    }
    expect(partition.regions[10 * width + 60], inInclusiveRange(1, 3));
    expect(partition.regions[169 * width + 60], inInclusiveRange(4, 6));
  });
}
