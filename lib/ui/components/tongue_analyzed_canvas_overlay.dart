import 'dart:ui' as ui;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/language.dart';
import '../../model/questionnaire_models.dart';
import '../../model/coating_coverage_display.dart';
import '../theme/breath_care_theme.dart';
import 'tongue_image_viewer.dart';
import 'tongue_outline_path.dart';

class TongueAnalyzedCanvasOverlay extends StatefulWidget {
  const TongueAnalyzedCanvasOverlay({
    super.key,
    required this.image,
    required this.modelOutput,
    this.overlay,
    this.showCoverage = true,
    this.enableLayerSettings = false,
    this.showBoundingBox = false,
    this.zoomToTongue = false,
    this.fitEditor = false,
    this.axisBase,
    this.axisTip,
    this.posteriorEnd,
    this.onPhotoTap,
  });

  final ui.Image image;
  final TongueSegmentationModelOutput modelOutput;
  final ui.Image? overlay;
  final bool showCoverage;
  final bool enableLayerSettings;
  final bool showBoundingBox;
  final bool zoomToTongue;
  final bool fitEditor;
  final NormalizedPoint? axisBase;
  final NormalizedPoint? axisTip;
  final NormalizedPoint? posteriorEnd;
  final ValueChanged<NormalizedPoint>? onPhotoTap;

  @override
  State<TongueAnalyzedCanvasOverlay> createState() =>
      _TongueAnalyzedCanvasOverlayState();
}

// Từng lớp có thể ẩn riêng khi xem hoặc xuất ảnh phân tích.
enum _Layer {
  coating('Rêu lưỡi', Icons.grain),
  percent('Phần trăm độ phủ', Icons.percent),
  names('Tên vùng A–F', Icons.abc),
  outline('Viền lưỡi', Icons.gesture, _Ink.yellow),
  dividers('Lưới chia vùng A–F', Icons.grid_on_outlined, _Ink.cyan),
  bbox('Khung bao (BBox)', Icons.crop_free, _Ink.white);

  const _Layer(this.title, this.icon, [this.defaultInk]);
  final String title;
  final IconData icon;
  final _Ink? defaultInk;

  String get colorTitle => switch (this) {
    _Layer.outline => 'Màu viền lưỡi',
    _Layer.dividers => 'Màu lưới A–F',
    _Layer.bbox => 'Màu khung bao (BBox)',
    _ => title,
  };
}

enum _Ink {
  yellow('Vàng', 0xFFFFDE46),
  cyan('Xanh ngọc', 0xFF54EEFF),
  green('Xanh lá', 0xFF32FF96),
  blue('Xanh dương', 0xFF2979FF),
  purple('Tím', 0xFFBB86FC),
  red('Đỏ', 0xFFFF3B30),
  orange('Cam', 0xFFFF931E),
  white('Trắng', 0xFFFFFFFF),
  black('Đen', 0xFF161A20);

  const _Ink(this.label, this.value);
  final String label;
  final int value;
  Color get color => Color(value);

  Color get contrast =>
      color.computeLuminance() > 0.38 ? Colors.black : Colors.white;
}

class _TongueAnalyzedCanvasOverlayState
    extends State<TongueAnalyzedCanvasOverlay> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'breathcare.analysis.hidden_layers.v1';
  static const _inkKey = 'breathcare.analysis.stroke_colors.v1';
  static Future<void>? _pendingSave;
  Map<_Layer, _Ink> _inks = const {};
  Set<_Layer> _hidden = const {};
  bool _edited = false;
  final _layers = ValueNotifier<int>(0);

  @override
  void dispose() {
    _layers.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _restoreLayers();
  }

  Future<void> _restoreLayers() async {
    try {
      final saving = _pendingSave;
      if (saving != null) await saving;
      final values = await Future.wait([
        if (widget.enableLayerSettings)
          _storage.read(key: _key)
        else
          Future<String?>.value(),
        _storage.read(key: _inkKey),
      ]);
      if (!mounted || _edited) return;
      final names = (values.first ?? '').split(',');
      final colors = (values.last ?? '').split(',');
      setState(() {
        _hidden = {
          for (final layer in _Layer.values)
            if (names.contains(layer.name)) layer,
          // Older versions had a single switch for the frame and grid.
          if (names.contains('grid')) ...[_Layer.dividers, _Layer.bbox],
        };
        _inks = {
          for (final layer in _Layer.values.where((l) => l.defaultInk != null))
            for (final ink in _Ink.values)
              if (colors.contains('${layer.name}=${ink.name}')) layer: ink,
        };
      });
      _layers.value++;
    } on Exception {
      // Storage is optional. All layers remain available in this session.
    }
  }

  void _updateSettings({Set<_Layer>? hidden, Map<_Layer, _Ink>? inks}) {
    if (!mounted) return;
    _edited = true;
    setState(() {
      if (hidden != null) _hidden = hidden;
      if (inks != null) _inks = inks;
    });
    _layers.value++;
    // Rapid changes must reach storage in the same order as the taps.
    final previous = _pendingSave;
    Future<void> save() async {
      if (previous != null) await previous;
      try {
        if (hidden != null) {
          await _storage.write(
            key: _key,
            value: hidden.map((l) => l.name).join(','),
          );
        }
        if (inks != null) {
          await _storage.write(
            key: _inkKey,
            value: inks.entries
                .map((e) => '${e.key.name}=${e.value.name}')
                .join(','),
          );
        }
      } on Exception {
        // Keep the chosen view even when device preferences are unavailable.
      }
    }

    final saving = save();
    _pendingSave = saving;
    saving.whenComplete(() {
      if (identical(saving, _pendingSave)) _pendingSave = null;
    });
  }

  bool _available(_Layer layer) {
    final output = widget.modelOutput;
    return switch (layer) {
      _Layer.coating => widget.overlay != null,
      _Layer.percent =>
        output.totalCoveragePercent != null ||
            (output.regions.isNotEmpty && output.regionCentroids.isNotEmpty),
      _Layer.names => output.regionCentroids.isNotEmpty,
      _Layer.dividers => output.dividerPolylines.any(
        (line) => line.length >= 2,
      ),
      _Layer.bbox =>
        widget.showBoundingBox &&
            (output.gridFrame.length == 4 || output.contourPoints.length >= 3),
      _Layer.outline =>
        output.contourPoints.length >= 3 || output.regionOutlines.isNotEmpty,
    };
  }

  Widget _inkButton(BuildContext sheet, _Layer layer, StateSetter refresh) {
    final selected = _inks[layer] ?? layer.defaultInk!;
    return IconButton(
      tooltip: context.tr(layer.colorTitle),
      icon: _swatch(selected, layer.icon),
      onPressed: () async {
        final next = await showDialog<_Ink>(
          context: sheet,
          builder: (dialog) => AlertDialog(
            scrollable: true,
            title: Text(context.tr(layer.colorTitle)),
            content: Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ink in _Ink.values)
                  IconButton(
                    tooltip: context.tr(ink.label),
                    isSelected: selected == ink,
                    icon: _swatch(ink, selected == ink ? Icons.check : null),
                    onPressed: () => Navigator.pop(dialog, ink),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, layer.defaultInk),
                child: Text(context.tr('Mặc định')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(context.tr('Hủy')),
              ),
            ],
          ),
        );
        if (next == null || !mounted || !sheet.mounted) return;
        _updateSettings(inks: {..._inks, layer: next});
        refresh(() {});
      },
    );
  }

  Widget _swatch(_Ink ink, IconData? icon) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: ink.color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.black26),
    ),
    child: Icon(icon, color: ink.contrast, size: 21),
  );

  void _openSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: BreathCareColors.surface,
      barrierColor: Colors.black26,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: StatefulBuilder(
            builder: (context, refresh) {
              void change(Set<_Layer> next) {
                _updateSettings(hidden: next);
                refresh(() {});
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Hiển thị ảnh lưỡi'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('Đóng cài đặt'),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const Divider(),
                  for (final layer in _Layer.values) ...[
                    if (layer == _Layer.outline) ...[
                      const Divider(),
                      Text(
                        context.tr('Chạm vào ô màu để đổi màu từng đường vẽ.'),
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                    Row(
                      children: [
                        if (layer.defaultInk != null)
                          _inkButton(context, layer, refresh),
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: layer.defaultInk == null
                                ? Icon(layer.icon)
                                : null,
                            title: Text(context.tr(layer.title)),
                            subtitle: !_available(layer)
                                ? Text(context.tr('Ảnh này chưa có dữ liệu'))
                                : null,
                            value:
                                _available(layer) && !_hidden.contains(layer),
                            onChanged: !_available(layer)
                                ? null
                                : (enabled) {
                                    final next = {..._hidden};
                                    if (enabled) {
                                      next.remove(layer);
                                    } else {
                                      next.add(layer);
                                    }
                                    change(next);
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                  TextButton.icon(
                    onPressed: _hidden.isEmpty ? null : () => change(const {}),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(context.tr('Hiện tất cả')),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hidden = widget.enableLayerSettings ? _hidden : const <_Layer>{};
    final showPercent = !hidden.contains(_Layer.percent);
    final imageSize = Size(
      widget.image.width.toDouble(),
      widget.image.height.toDouble(),
    );
    final imageRect = Offset.zero & imageSize;
    final contour = widget.modelOutput.contourPoints;
    var crop = imageRect;
    if (widget.zoomToTongue &&
        contour.length >= 3 &&
        contour.every((point) => point.x.isFinite && point.y.isFinite)) {
      // Match the frame drawn from the segmented tongue, including in history.
      final bounds =
          (Path()..addPolygon([
                for (final point in [
                  ...contour,
                  ...widget.modelOutput.gridFrame,
                ])
                  Offset(point.x * imageSize.width, point.y * imageSize.height),
              ], true))
              .getBounds()
              .intersect(imageRect);
      if (bounds.width >= 1 && bounds.height >= 1) {
        final horizontalMargin = bounds.width * 0.08;
        final verticalMargin = bounds.height * 0.08;
        crop = Rect.fromLTRB(
          bounds.left - horizontalMargin,
          bounds.top - verticalMargin,
          bounds.right + horizontalMargin,
          bounds.bottom + verticalMargin,
        ).intersect(imageRect);
      }
    }
    // A short or wide tongue must not switch the analysis viewport to landscape.
    // Expand the viewport vertically instead of cutting off the lateral edges.
    if (widget.zoomToTongue && crop.width / crop.height > .89) {
      final height = crop.width / .89;
      final top = (crop.center.dy - height / 2).clamp(
        0.0,
        (imageRect.height - height).clamp(0.0, double.infinity),
      );
      crop = Rect.fromLTWH(
        crop.left,
        height > imageRect.height ? (imageRect.height - height) / 2 : top,
        crop.width,
        height,
      );
    }
    final coverage = widget.modelOutput.totalCoveragePercent;
    Widget buildArtwork(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) {
        final hidden = widget.enableLayerSettings ? _hidden : const <_Layer>{};
        final showCoating = !hidden.contains(_Layer.coating);
        final showPercent = !hidden.contains(_Layer.percent);
        final showNames = !hidden.contains(_Layer.names);
        final box = _photoRect(imageSize, crop, constraints.biggest);
        final artwork = ColoredBox(
          color: BreathCareColors.textPrimary,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fromRect(
                rect: box,
                child: RawImage(image: widget.image, fit: BoxFit.fill),
              ),
              if (showCoating && widget.overlay != null)
                Positioned.fromRect(
                  rect: box,
                  child: RawImage(image: widget.overlay, fit: BoxFit.fill),
                ),
              Semantics(
                label: context.tr(
                  [
                    if (showNames &&
                        widget.modelOutput.regions.isEmpty &&
                        widget.modelOutput.regionCentroids.isNotEmpty)
                      'Hàng sau A, B, C. Hàng trước D, E, F.',
                    for (final region in widget.modelOutput.regions)
                      if (showNames || showPercent)
                        [
                          if (showNames) region.regionName,
                          if (showPercent)
                            CoatingCoverageDisplay.percent(
                              region.coatingCoveragePercentage,
                            ),
                        ].join(' '),
                  ].join(', '),
                ),
                child: CustomPaint(
                  painter: _TongueOverlayPainter(
                    photoRect: box,
                    textScaler: MediaQuery.textScalerOf(context),
                    modelOutput: widget.modelOutput,
                    axisBase: widget.axisBase,
                    axisTip: widget.axisTip,
                    posteriorEnd: widget.posteriorEnd,
                    hidden: hidden,
                    inks: _inks,
                    showBoundingBox: widget.showBoundingBox,
                  ),
                ),
              ),
            ],
          ),
        );
        final photoTap = widget.onPhotoTap;
        if (photoTap == null) return artwork;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final point = details.localPosition;
            if (!box.contains(point)) return;
            photoTap(
              NormalizedPoint(
                (point.dx - box.left) / box.width,
                (point.dy - box.top) / box.height,
              ),
            );
          },
          child: artwork,
        );
      },
    );
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: crop.size.aspectRatio.clamp(0.65, 1.85),
        child: widget.enableLayerSettings
            ? TongueImageViewer(
                key: ObjectKey(widget.image),
                buildArtwork: buildArtwork,
                onSettings: _openSettings,
                layers: _layers,
                aspectRatio: crop.size.aspectRatio,
                imageSize: imageSize,
                coverage: coverage,
                regionCount: widget.modelOutput.regionCentroids.isEmpty
                    ? widget.modelOutput.regions.length
                    : widget.modelOutput.regionCentroids.length,
              )
            : buildArtwork(context),
      ),
    );
    // In the editor the parent reserves space for controls. The artwork uses
    // the actual viewport for both BoxFit.contain and inverse hit testing.
    if (widget.fitEditor) return photo;

    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: BreathCareColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          photo,
          if (widget.enableLayerSettings)
            Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                context.tr(
                  'Chạm để xem toàn màn hình. Dùng hai ngón tay để thu phóng.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ),
          if (showPercent && widget.modelOutput.regions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final band in const [
                  (CoatingCoverageDisplay.green, '< 40%'),
                  (CoatingCoverageDisplay.yellow, '40–<70%'),
                  (CoatingCoverageDisplay.red, '≥ 70%'),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 10, color: Color(band.$1)),
                      const SizedBox(width: 5),
                      Text(
                        context.tr(band.$2),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (showPercent && widget.showCoverage && coverage != null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                context.tr(
                  'Độ phủ rêu ước tính ${coverage.toStringAsFixed(1)}%',
                ),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Rect _photoRect(Size imageSize, Rect crop, Size viewSize) {
  final destination = Alignment.center.inscribe(
    applyBoxFit(BoxFit.contain, crop.size, viewSize).destination,
    Offset.zero & viewSize,
  );
  final scale = destination.width / crop.width;
  return Rect.fromLTWH(
    destination.left - crop.left * scale,
    destination.top - crop.top * scale,
    imageSize.width * scale,
    imageSize.height * scale,
  );
}

class _TongueOverlayPainter extends CustomPainter {
  const _TongueOverlayPainter({
    required this.photoRect,
    required this.textScaler,
    required this.modelOutput,
    required this.axisBase,
    required this.axisTip,
    required this.posteriorEnd,
    required this.hidden,
    required this.inks,
    required this.showBoundingBox,
  });

  final Set<_Layer> hidden;
  final Map<_Layer, _Ink> inks;

  Color _color(_Layer layer) => (inks[layer] ?? layer.defaultInk!).color;
  final Rect photoRect;
  final TextScaler textScaler;
  final TongueSegmentationModelOutput modelOutput;
  final NormalizedPoint? axisBase;
  final NormalizedPoint? axisTip;
  final NormalizedPoint? posteriorEnd;
  final bool showBoundingBox;

  @override
  void paint(Canvas canvas, Size size) {
    final box = photoRect;
    Offset point(NormalizedPoint p) =>
        Offset(box.left + p.x * box.width, box.top + p.y * box.height);

    final contour = modelOutput.contourPoints.map(point).toList();
    final frame = modelOutput.gridFrame.map(point).toList();
    final showNames = !hidden.contains(_Layer.names);
    final showPercent = !hidden.contains(_Layer.percent);
    final hasGrid = frame.length == 4;
    final tongue = Path();
    if (contour.length >= 3) {
      tongue.addPolygon(contour, true);
    } else if (modelOutput.regionOutlines.isNotEmpty) {
      // Legacy records can have regional polygons but no tongue contour.
      // Union removes shared edges so they cannot re-enable the dividers.
      var merged = Path();
      for (final loops in modelOutput.regionOutlines.values) {
        final region = Path();
        for (final loop in loops) {
          if (loop.length >= 3) {
            region.addPolygon(loop.map(point).toList(), true);
          }
        }
        merged = Path.combine(PathOperation.union, merged, region);
      }
      tongue.addPath(merged, Offset.zero);
    }
    canvas.save();
    canvas.clipRect(box.intersect(Offset.zero & size));
    if (showBoundingBox && !hidden.contains(_Layer.bbox)) {
      final bounds = Path();
      if (hasGrid) {
        bounds.addPolygon(frame, true);
      } else if (contour.length >= 3) {
        bounds.addRect(tongue.getBounds());
      }
      _drawDashed(canvas, bounds, _color(_Layer.bbox));
    }
    if (!hidden.contains(_Layer.dividers)) {
      final cuts = Path();
      for (final line in modelOutput.dividerPolylines) {
        if (line.length >= 2) cuts.addPolygon(line.map(point).toList(), false);
      }
      _drawDashed(canvas, cuts, _color(_Layer.dividers));
    }
    if (!hidden.contains(_Layer.outline) && !tongue.getBounds().isEmpty) {
      // Stroke inward so even the edges touching the photo stay visible.
      // Draw last so a grid crossing never changes the contour's color.
      // Both the stroke and its inner clip must use the same smooth path.
      // Clipping to the pixel mask would bring back its stair-step edges.
      final outline = smoothTongueOutline(tongue);
      canvas.clipPath(outline, doAntiAlias: true);
      canvas.drawPath(
        outline,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.6
          ..strokeJoin = StrokeJoin.round
          ..color = _color(_Layer.outline),
      );
    }
    canvas.restore();

    final base = axisBase;
    if (base != null) {
      final tip = axisTip;
      final second = posteriorEnd;
      if (second != null) {
        canvas.drawLine(
          point(base),
          point(second),
          Paint()
            ..strokeWidth = 2
            ..color = Colors.white,
        );
        _drawAxis(canvas, point(second), null);
      }
      if (tip != null && hasGrid) {
        // Axis hints may be inset. Show the actual posterior and tip limits.
        final edge = frame[1] - frame[0];
        final offset = point(base) - frame[0];
        final fraction =
            (offset.dx * edge.dx + offset.dy * edge.dy) / edge.distanceSquared;
        _drawAxis(
          canvas,
          frame[0] + edge * fraction,
          frame[3] + edge * fraction,
        );
      } else {
        _drawAxis(canvas, point(base), tip == null ? null : point(tip));
      }
    }

    if (!showNames && !showPercent) return;
    final visiblePhoto = box.intersect(Offset.zero & size);
    final labelBoxes = <Rect>[];
    for (final entry in modelOutput.regionCentroids.entries) {
      final index = entry.key.codeUnitAt(0) - 'A'.codeUnitAt(0);
      final matching = modelOutput.regions.where(
        (region) => region.regionIndex == index,
      );
      final region = matching.firstOrNull;
      if (region == null || !showPercent) {
        if (!showNames) continue;
        final center = point(entry.value);
        final letter = TextPainter(
          text: TextSpan(
            text: entry.key,
            style: const TextStyle(
              color: Color(0xFF123C48),
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
          textScaler: textScaler.clamp(maxScaleFactor: 1.35),
        )..layout();
        final radius = letter.height / 2 + 3;
        canvas.drawCircle(center, radius, Paint()..color = Colors.white);
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..color = const Color(0xFF245664)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
        );
        letter.paint(
          canvas,
          center - Offset(letter.width / 2, letter.height / 2),
        );
        letter.dispose();
        continue;
      }
      final color = Color(
        CoatingCoverageDisplay.color(region.coatingCoveragePercentage),
      );
      final label = TextPainter(
        text: TextSpan(
          text: [
            if (showNames) entry.key,
            CoatingCoverageDisplay.percent(region.coatingCoveragePercentage),
          ].join(' '),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      final anchor = point(entry.value);
      final width = label.width + 10;
      final height = label.height + 6;
      final horizontalInset = (width / 2).clamp(0.0, visiblePhoto.width / 2);
      final verticalInset = (height / 2).clamp(0.0, visiblePhoto.height / 2);
      var bounds = Rect.fromCenter(
        center: anchor,
        width: width,
        height: height,
      );
      for (final offset in [
        Offset.zero,
        Offset(0, height + 4),
        Offset(0, -height - 4),
        Offset(width + 4, 0),
        Offset(-width - 4, 0),
        Offset(0, 2 * (height + 4)),
      ]) {
        final candidate = anchor + offset;
        final center = Offset(
          candidate.dx.clamp(
            visiblePhoto.left + horizontalInset,
            visiblePhoto.right - horizontalInset,
          ),
          candidate.dy.clamp(
            visiblePhoto.top + verticalInset,
            visiblePhoto.bottom - verticalInset,
          ),
        );
        bounds = Rect.fromCenter(center: center, width: width, height: height);
        if (!labelBoxes.any((other) => other.inflate(2).overlaps(bounds))) {
          break;
        }
      }
      labelBoxes.add(bounds);
      final center = bounds.center;
      if ((center - anchor).distance > height / 2) {
        canvas.drawLine(
          anchor,
          center,
          Paint()
            ..color = color
            ..strokeWidth = 1.2,
        );
      }
      label.paint(canvas, center - Offset(label.width / 2, label.height / 2));
      label.dispose();
    }
  }

  void _drawDashed(Canvas canvas, Path path, Color color) {
    final dashed = Path();
    for (final segment in path.computeMetrics()) {
      for (var d = 0.0; d < segment.length; d += 10) {
        dashed.addPath(segment.extractPath(d, d + 6), Offset.zero);
      }
    }
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
      dashed,
      paint
        ..strokeWidth = 3.3
        ..color = color.computeLuminance() > 0.38
            ? Colors.black54
            : Colors.white70,
    );
    canvas.drawPath(
      dashed,
      paint
        ..strokeWidth = 1.8
        ..color = color,
    );
  }

  void _drawAxis(Canvas canvas, Offset base, Offset? tip) {
    const axisColor = BreathCareColors.primaryContainer;
    final outline = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final line = Paint()
      ..color = axisColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (tip != null && (tip - base).distance > 12) {
      final step = (tip - base) / (tip - base).distance;
      final side = Offset(-step.dy, step.dx);
      final arrowEnd = tip - step * 9;
      final arrow = Path()
        ..moveTo(base.dx, base.dy)
        ..lineTo(arrowEnd.dx, arrowEnd.dy);
      final left = arrowEnd - step * 8 + side * 5;
      final right = arrowEnd - step * 8 - side * 5;
      arrow
        ..moveTo(left.dx, left.dy)
        ..lineTo(arrowEnd.dx, arrowEnd.dy)
        ..lineTo(right.dx, right.dy);
      canvas.drawPath(arrow, outline);
      canvas.drawPath(arrow, line);
    }
    for (final mark in [base, ?tip]) {
      canvas.drawCircle(mark, 6, Paint()..color = Colors.black87);
      canvas.drawCircle(mark, 4, Paint()..color = axisColor);
    }
  }

  @override
  bool shouldRepaint(covariant _TongueOverlayPainter oldDelegate) =>
      hidden != oldDelegate.hidden ||
      inks != oldDelegate.inks ||
      photoRect != oldDelegate.photoRect ||
      textScaler != oldDelegate.textScaler ||
      showBoundingBox != oldDelegate.showBoundingBox ||
      modelOutput != oldDelegate.modelOutput ||
      axisBase != oldDelegate.axisBase ||
      posteriorEnd != oldDelegate.posteriorEnd ||
      axisTip != oldDelegate.axisTip;
}
