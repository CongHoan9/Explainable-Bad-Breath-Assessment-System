import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';

class MobileUNetSegmenter implements TongueSegmenter {
  final TensorRunner runner;
  final int size;

  final int classes;

  MobileUNetSegmenter({
    required this.runner,
    this.size = 320,
    this.classes = 3,
  });

  @override
  Future<TongueMasks> segment(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    return _restore(await _run(input.values), input.geometry);
  }

  Future<(TongueMasks, TongueMasks?)> segmentWithHorizontalFlip(
    RgbImage image,
  ) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    final logits = await _run(input.values);
    final original = _restore(logits, input.geometry);
    try {
      final mirror = await _run(_flipContent(input.values, input.geometry, 3));
      if (mirror.values.length != logits.values.length) {
        return (original, null);
      }
      final combined = _flipContent(mirror.values, input.geometry, classes);
      for (var i = 0; i < combined.length; i++) {
        combined[i] = (combined[i] + logits.values[i]) * .5;
      }
      return (
        original,
        _restore(
          TensorData(values: combined, shape: mirror.shape),
          input.geometry,
        ),
      );
    } catch (_) {
      // The first pass still provides a valid surface if the second pass fails.
      return (original, null);
    }
  }

  Future<TensorData> _run(Float32List values) =>
      runner.run(values, Int32List.fromList(<int>[1, 3, size, size]));

  TongueMasks _restore(TensorData output, LetterboxGeometry geometry) =>
      VisionPreprocessing.restoreLabels(output, geometry, classes: classes);

  // Reflect the content about its own center. Uneven padding stays in place.
  Float32List _flipContent(
    Float32List values,
    LetterboxGeometry geometry,
    int channels,
  ) {
    final reflected = Float32List.fromList(values);
    final plane = size * size;
    for (var c = 0; c < channels; c++) {
      for (var y = geometry.y; y < geometry.y + geometry.height; y++) {
        final start = c * plane + y * size + geometry.x;
        for (var x = 0; x < geometry.width; x++) {
          reflected[start + x] = values[start + geometry.width - 1 - x];
        }
      }
    }
    return reflected;
  }

  @override
  void close() => runner.close();
}
