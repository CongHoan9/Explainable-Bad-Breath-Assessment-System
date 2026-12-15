import 'dart:ui' as ui;

import '../../model/questionnaire_models.dart';
import 'tongue_mask_visualizer.dart';
import 'vision_types.dart';
import 'tongue_portrait.dart';

/// Upright preview with a reversible mapping to the original pixel mask.
class TonguePhotoPreview {
  final ui.Image image;
  final TonguePortrait? portrait;
  final List<NormalizedPoint> contourPoints;
  final NormalizedPoint? base;
  final NormalizedPoint? tip;
  final List<List<NormalizedPoint>> dividers;
  final List<NormalizedPoint> gridFrame;
  final Map<String, NormalizedPoint> regionCenters;

  const TonguePhotoPreview({
    required this.image,
    this.portrait,
    required this.contourPoints,
    this.base,
    this.tip,
    this.dividers = const [],
    this.gridFrame = const [],
    this.regionCenters = const {},
  });

  factory TonguePhotoPreview.fromPhoto(
    ui.Image source,
    ContourExtraction contour,
    TongueLandmarks axis, {
    required RegionDividerGeometry guides,
  }) {
    final view = TonguePortrait.along(source.width, source.height, axis);
    return TonguePhotoPreview(
      image: view.render(source),
      portrait: view,
      contourPoints: view.line(contour.normalizedPoints),
      base: view.project(axis.base),
      tip: view.project(axis.tip),
      dividers: guides.dividerPolylines.map(view.line).toList(),
      gridFrame: view.line(guides.gridFrame),
      regionCenters: guides.regionCentroids.map(
        (k, p) => MapEntry(k, view.point(p)),
      ),
    );
  }

  PixelPoint sourcePoint(NormalizedPoint point) =>
      portrait?.inverse(point) ??
      PixelPoint(point.x * image.width, point.y * image.height);

  void dispose() => image.dispose();
}
