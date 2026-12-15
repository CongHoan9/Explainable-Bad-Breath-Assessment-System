import 'dart:ui' as ui;

import '../../model/questionnaire_models.dart';
import 'tongue_mask_visualizer.dart';
import 'vision_types.dart';

/// Preview and guides in the original photo coordinate system.
class TonguePhotoPreview {
  final ui.Image image;
  final List<NormalizedPoint> contourPoints;
  final NormalizedPoint? base;
  final NormalizedPoint? tip;
  final List<List<NormalizedPoint>> dividers;
  final List<NormalizedPoint> gridFrame;
  final Map<String, NormalizedPoint> regionCenters;

  const TonguePhotoPreview({
    required this.image,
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
    NormalizedPoint normalize(PixelPoint p) =>
        NormalizedPoint(p.x / source.width, p.y / source.height);
    return TonguePhotoPreview(
      image: source.clone(),
      contourPoints: contour.normalizedPoints,
      base: normalize(axis.base),
      tip: normalize(axis.tip),
      dividers: guides.dividerPolylines,
      gridFrame: guides.gridFrame,
      regionCenters: guides.regionCentroids,
    );
  }

  PixelPoint sourcePoint(NormalizedPoint point) =>
      PixelPoint(point.x * image.width, point.y * image.height);

  void dispose() => image.dispose();
}
