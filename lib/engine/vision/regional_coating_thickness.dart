import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../model/questionnaire_models.dart';
import 'vision_preprocessing.dart';
import 'vision_types.dart';

/// Estimates thickness from each visible region using the image-level classifier.
class RegionalCoatingThickness {
  static const assetPath =
      'assets/models/research/tongue_coating_thickness_v1.onnx';
  static const inputSize = 224;
  static const _padding = 0x7c7468;
  static const _minSide = 24;
  static const _minCoatingPixels = 64;
  static const _minCoveragePercent = 3;
  static const _minModelScore = 0.65;

  const RegionalCoatingThickness();

  Future<List<CoatingThicknessEstimate>> estimate(
    RgbImage image,
    PartitionResult partition, {
    required Future<TensorRunner> Function() loadModel,
  }) async {
    final bounds = List.generate(partition.coverage.length, (_) => _Bounds());
    for (var i = 0; i < partition.regions.length; i++) {
      final region = partition.regions[i];
      if (region == 0) continue;
      bounds[region - 1].include(i % image.width, i ~/ image.width);
    }

    TensorRunner? model;
    CoatingThicknessEstimate? wholeTongue;
    var loadFailed = false;
    final estimates = <CoatingThicknessEstimate>[];
    try {
      for (var i = 0; i < bounds.length; i++) {
        final region = partition.coverage[i];
        final roi = bounds[i];
        if (region.coatingPixels == 0) {
          estimates.add(CoatingThicknessEstimate.noCoating);
          continue;
        }
        if (region.coatingPixels < _minCoatingPixels ||
            region.coveragePercent < _minCoveragePercent ||
            roi.width < _minSide ||
            roi.height < _minSide) {
          estimates.add(CoatingThicknessEstimate.uncertain);
          continue;
        }
        if (loadFailed) {
          estimates.add(CoatingThicknessEstimate.unavailable);
          continue;
        }
        try {
          if (model == null) {
            model = await loadModel();
            final all = _Bounds();
            for (final regionBounds in bounds) {
              if (regionBounds.width > 0 && regionBounds.height > 0) {
                all.include(regionBounds.left, regionBounds.top);
                all.include(regionBounds.right - 1, regionBounds.bottom - 1);
              }
            }
            wholeTongue = await _predict(model, _crop(image, all));
          }
          final regional = await _predict(model, _crop(image, roi));
          final wholeIsClear =
              wholeTongue == CoatingThicknessEstimate.thick ||
              wholeTongue == CoatingThicknessEstimate.thin;
          final regionIsClear =
              regional == CoatingThicknessEstimate.thick ||
              regional == CoatingThicknessEstimate.thin;
          estimates.add(
            wholeIsClear && regionIsClear && regional != wholeTongue
                ? CoatingThicknessEstimate.uncertain
                : regional,
          );
        } on PlatformException {
          loadFailed = model == null;
          estimates.add(CoatingThicknessEstimate.unavailable);
        } on MissingPluginException {
          loadFailed = model == null;
          estimates.add(CoatingThicknessEstimate.unavailable);
        } on StateError {
          loadFailed = model == null;
          estimates.add(CoatingThicknessEstimate.unavailable);
        }
      }
    } finally {
      model?.close();
    }
    return estimates;
  }

  static RgbImage _crop(RgbImage image, _Bounds roi) {
    // Retain surrounding tissue, matching the photographic training inputs.
    return VisionPreprocessing.crop(
      image,
      PixelBox(
        left: roi.left,
        top: roi.top,
        right: roi.right,
        bottom: roi.bottom,
      ),
      0.2,
    ).$1;
  }

  static Future<CoatingThicknessEstimate> _predict(
    TensorRunner model,
    RgbImage image,
  ) async {
    final input = VisionPreprocessing.letterbox(
      image,
      inputSize,
      imagenet: true,
      rgbPadding: _padding,
    );
    return _classify(
      await model.run(
        input.values,
        Int32List.fromList([1, 3, inputSize, inputSize]),
      ),
    );
  }

  static CoatingThicknessEstimate _classify(TensorData result) {
    final values = result.values;
    if (result.shape.length != 2 ||
        result.shape[0] != 1 ||
        result.shape[1] != 2 ||
        values.length != 2 ||
        values.any((value) => !value.isFinite)) {
      return CoatingThicknessEstimate.unavailable;
    }
    final difference = values[0] - values[1];
    final score = 1 / (1 + math.exp(-difference.abs()));
    if (score < _minModelScore) return CoatingThicknessEstimate.uncertain;
    return difference > 0
        ? CoatingThicknessEstimate.thick
        : CoatingThicknessEstimate.thin;
  }
}

class _Bounds {
  var left = 1 << 30;
  var top = 1 << 30;
  var right = 0;
  var bottom = 0;

  int get width => right - left;
  int get height => bottom - top;

  void include(int x, int y) {
    left = math.min(left, x);
    top = math.min(top, y);
    right = math.max(right, x + 1);
    bottom = math.max(bottom, y + 1);
  }
}
