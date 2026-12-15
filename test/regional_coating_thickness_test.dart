import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/regional_coating_thickness.dart';
import 'package:mobileapp/engine/vision/vision_types.dart';
import 'package:mobileapp/model/questionnaire_models.dart';

void main() {
  test(
    'Runs the classifier on eligible A–F crops and preserves their order',
    () async {
      const side = 32;
      const width = 3 * side;
      const height = 2 * side;
      const coatingCounts = [128, 128, 128, 128, 0, 1];
      final regions = Uint8List.fromList([
        for (var y = 0; y < height; y++)
          for (var x = 0; x < width; x++) 1 + x ~/ side + 3 * (y ~/ side),
      ]);
      final image = RgbImage(
        width: width,
        height: height,
        pixels: Int32List.fromList(
          regions.map((id) => (id * 30) << 16).toList(),
        ),
      );
      final partition = PartitionResult(
        regions: regions,
        coverage: List.generate(
          coatingCounts.length,
          (i) => RegionCoverage(
            name: String.fromCharCode(65 + i),
            tonguePixels: side * side,
            coatingPixels: coatingCounts[i],
          ),
        ),
        total: RegionCoverage(
          name: 'Total',
          tonguePixels: width * height,
          coatingPixels: 513,
        ),
      );
      final runner = _ThicknessRunner();
      var loads = 0;
      final estimates = await const RegionalCoatingThickness().estimate(
        image,
        partition,
        loadModel: () async {
          loads++;
          return runner;
        },
      );
      expect(estimates, [
        CoatingThicknessEstimate.thick,
        CoatingThicknessEstimate.thin,
        CoatingThicknessEstimate.uncertain,
        CoatingThicknessEstimate.unavailable,
        CoatingThicknessEstimate.noCoating,
        CoatingThicknessEstimate.uncertain,
      ]);
      expect(loads, 1);
      expect(runner.closed, isTrue);
      expect(runner.runs, 5);
      final consistent = await const RegionalCoatingThickness().estimate(
        image,
        partition,
        loadModel: () async => _ThicknessRunner(wholeThin: true),
      );
      expect(consistent[0], CoatingThicknessEstimate.uncertain);
      expect(consistent[1], CoatingThicknessEstimate.thin);
    },
  );
}

class _ThicknessRunner extends TensorRunner {
  _ThicknessRunner({this.wholeThin = false});

  final bool wholeThin;
  var runs = 0;
  var closed = false;

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    const size = RegionalCoatingThickness.inputSize;
    expect(shape, [1, 3, size, size]);
    runs++;
    expect(values.length, 3 * size * size);
    expect(values.every((value) => value.isFinite), isTrue);
    final logits = switch (runs) {
      1 => wholeThin ? [-2.0, 2.0] : [0.0, 0.0],
      2 => [4.0, 1.0],
      3 => [-2.0, 2.0],
      4 => [0.1, -0.1],
      _ => [double.nan, 0.0],
    };
    return TensorData(
      values: Float32List.fromList(logits),
      shape: Int32List.fromList([1, 2]),
    );
  }

  @override
  void close() => closed = true;
}
