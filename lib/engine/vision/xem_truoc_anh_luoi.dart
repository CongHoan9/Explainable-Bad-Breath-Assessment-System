import 'dart:ui' as ui;

import '../../model/du_lieu_bang_hoi.dart';
import 'hien_thi_mat_na_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';
import 'can_chinh_anh_luoi.dart';

/// Ảnh xem trước đã căn thẳng, cho phép đổi điểm chạm về tọa độ ảnh gốc.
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
    // Dùng cùng khung cắt với ảnh kết quả để giữ vị trí lưới sau xác nhận.
    final view = TonguePortrait.along(
      source.width,
      source.height,
      axis,
      contour: contour.normalizedPoints,
    );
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
