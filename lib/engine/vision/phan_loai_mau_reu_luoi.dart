import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../model/du_lieu_mau_reu_luoi.dart';
import 'dau_vao_mau_reu_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';

class TongueCoatingColorModel {
  static const assetPath =
      'assets/models/research/tongue_coating_color_v1.onnx';
  static const manifestPath =
      'assets/models/research/tongue_coating_color_v1.json';
  static const inputSize = TongueCoatingColorInput.size;

  const TongueCoatingColorModel();

  /// Chỉ ước tính màu khi có ít nhất 64 điểm ảnh mang nhãn rêu.
  Future<TongueCoatingColor> estimate(
    RgbImage image,
    TongueMasks masks, {
    required Future<TensorRunner> Function() loadModel,
    Future<String> Function()? loadManifest,
  }) async {
    if (masks.labels.where((label) => label == 2).take(64).length < 64) {
      return const TongueCoatingColor(status: CoatingColorStatus.uncertain);
    }
    TensorRunner? runner;
    try {
      final manifest = jsonDecode(
        await (loadManifest?.call() ?? rootBundle.loadString(manifestPath)),
      );
      final thresholds = _thresholds(manifest);
      final tensor = TongueCoatingColorInput.prepare(image, masks);
      runner = await loadModel();
      final result = await runner.run(
        tensor,
        Int32List.fromList([1, 3, inputSize, inputSize]),
      );
      return decode(result, thresholds);
    } on Exception {
      return const TongueCoatingColor(status: CoatingColorStatus.unavailable);
    } on ArgumentError {
      return const TongueCoatingColor(status: CoatingColorStatus.uncertain);
    } on StateError {
      return const TongueCoatingColor(status: CoatingColorStatus.unavailable);
    } finally {
      runner?.close();
    }
  }

  static List<double> _thresholds(dynamic manifest) {
    const labels = TongueCoatingColor.labels;
    if (manifest is! Map ||
        manifest['schema_version'] != 1 ||
        manifest['task'] != 'image_level_multilabel_tongue_coating_color') {
      throw const FormatException('Unsupported coating color manifest');
    }
    final input = manifest['input'];
    final output = manifest['output'];
    if (input is! Map ||
        output is! Map ||
        input['shape'].toString() != [1, 3, inputSize, inputSize].toString() ||
        input['channels'] != 'RGB' ||
        input['dtype'] != 'float32' ||
        input['mean'].toString() != [.485, .456, .406].toString() ||
        input['std'].toString() != [.229, .224, .225].toString() ||
        input['padding_rgb'].toString() != [0, 0, 0].toString() ||
        output['activation'] != 'sigmoid' ||
        output['labels'].toString() != labels.toString()) {
      throw const FormatException('Coating color tensor contract mismatch');
    }
    final values = output['thresholds'];
    if (values is! List ||
        values.length != labels.length ||
        values.any(
          (value) =>
              value is! num || !value.isFinite || value <= 0 || value >= 1,
        )) {
      throw const FormatException('Invalid color thresholds');
    }
    return values.map((value) => (value as num).toDouble()).toList();
  }

  /// So từng màu với ngưỡng riêng, đánh dấu chưa rõ nếu quá sát ngưỡng.
  static TongueCoatingColor decode(TensorData result, List<double> thresholds) {
    const labels = TongueCoatingColor.labels;
    if (result.shape.length != 2 ||
        result.shape[0] != 1 ||
        result.shape[1] != labels.length ||
        result.values.length != labels.length ||
        result.values.any((value) => !value.isFinite) ||
        thresholds.length != labels.length ||
        thresholds.any(
          (value) => !value.isFinite || value <= 0 || value >= 1,
        )) {
      return const TongueCoatingColor(status: CoatingColorStatus.unavailable);
    }
    final scores = <String, double>{};
    final colors = <String>[];
    var nearThreshold = false;
    for (var i = 0; i < labels.length; i++) {
      final logit = result.values[i].clamp(-60.0, 60.0);
      final score = 1 / (1 + math.exp(-logit));
      scores[labels[i]] = score;
      if (score >= thresholds[i]) colors.add(labels[i]);
      if ((score - thresholds[i]).abs() < .05) nearThreshold = true;
    }
    // Trắng và vàng là cặp màu duy nhất xuất hiện cùng nhau khi huấn luyện.
    final supportedMix =
        colors.length == 1 ||
        colors.length == 2 &&
            colors.contains('white') &&
            colors.contains('yellow');
    return TongueCoatingColor(
      status: supportedMix && !nearThreshold
          ? CoatingColorStatus.estimated
          : CoatingColorStatus.uncertain,
      colors: List.unmodifiable(colors),
      scores: Map.unmodifiable(scores),
    );
  }
}
