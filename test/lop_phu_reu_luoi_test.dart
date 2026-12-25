import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/data/kho_cau_hoi.dart';
import 'package:mobileapp/engine/vision/hinh_hoc_luoi.dart';
import 'package:mobileapp/engine/vision/hien_thi_mat_na_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/model/hien_thi_do_phu_reu.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/ui/man_hinh_ket_qua.dart';
import 'package:mobileapp/ui/components/lop_phu_phan_tich_luoi.dart';

void main() {
  test('Coverage colors include the 40 and 70 percent boundaries', () {
    expect(CoatingCoverageDisplay.color(0), CoatingCoverageDisplay.green);
    expect(CoatingCoverageDisplay.color(39.99), CoatingCoverageDisplay.green);
    expect(CoatingCoverageDisplay.color(40), CoatingCoverageDisplay.yellow);
    expect(CoatingCoverageDisplay.color(69.99), CoatingCoverageDisplay.yellow);
    expect(CoatingCoverageDisplay.color(70), CoatingCoverageDisplay.red);
    expect(CoatingCoverageDisplay.color(100), CoatingCoverageDisplay.red);
  });

  test('Colored dots stay on coating pixels and preserve coverage counts', () {
    const width = 90;
    const height = 90;
    final masks = TongueMasks(
      width: width,
      height: height,
      labels: Uint8List.fromList([
        for (var y = 0; y < height; y++)
          for (var x = 0; x < width; x++)
            x < 5 || x >= 85 || y < 5 || y >= 85
                ? 0
                : x < 31 && y % 5 == 0 ||
                      x >= 31 && x < 58 && y.isEven ||
                      x >= 58
                ? 2
                : 1,
      ]),
    );
    final partition = TongueGeometry.partition(
      masks,
      const TongueLandmarks(
        base: PixelPoint(45, 8),
        tip: PixelPoint(45, 81),
        confirmed: true,
      ),
    );
    final before = Uint8List.fromList(masks.labels);
    final rgba = TongueMaskVisualizer.renderOverlayRgba(
      masks,
      partition: partition,
      showRegionTint: false,
    );
    final colors = <int>{};
    var dots = 0;
    for (var i = 0; i < masks.labels.length; i++) {
      if (rgba[i * 4 + 3] == 0) continue;
      dots++;
      expect(masks.labels[i], 2);
      colors.add(
        0xFF000000 | rgba[i * 4] << 16 | rgba[i * 4 + 1] << 8 | rgba[i * 4 + 2],
      );
    }
    expect(
      colors,
      containsAll([
        CoatingCoverageDisplay.green,
        CoatingCoverageDisplay.yellow,
        CoatingCoverageDisplay.red,
      ]),
    );
    expect(dots, greaterThan(0));
    expect(dots, lessThan(partition.total.coatingPixels / 2));
    expect(masks.labels, orderedEquals(before));
    expect(
      TongueMaskVisualizer.renderOverlayRgba(
        masks,
        partition: partition,
        showCoatingOverlay: false,
      ),
      everyElement(0),
    );
  });

  test('Tongue contour encloses both labels, ignoring holes and disconnected noise', () {
    const width = 50;
    const height = 60;
    final labels = Uint8List(width * height);
    final masks = TongueMasks(width: width, height: height, labels: labels);
    expect(
      TongueMaskVisualizer.extractTongueContour(masks).normalizedPoints,
      isEmpty,
    );
    labels[1] = 1;
    for (var y = 10; y < height; y++) {
      for (var x = 5; x < 45; x++) {
        // Concave edge, a small internal gap, and coating right up to the edge.
        if (x < 10 && y >= 20 && y < 24) continue;
        if (x == 15 && y == 16) continue;
        labels[y * width + x] = x < 21 ? 1 : 2;
      }
    }
    final original = Uint8List.fromList(labels);
    final contour = TongueMaskVisualizer.extractTongueContour(masks);
    final path = Path()
      ..addPolygon([
        for (final p in contour.normalizedPoints)
          Offset(p.x * width, p.y * height),
      ], true);
    expect(path.getBounds(), const Rect.fromLTRB(5, 10, 45, 60));
    expect(contour.svgPath.endsWith('Z'), isTrue);
    expect(path.contains(const Offset(6, 22)), isFalse);
    expect(path.contains(const Offset(15.5, 16.5)), isTrue);
    expect(path.contains(const Offset(44.5, 59.5)), isTrue);
    expect(labels, orderedEquals(original));
  });

  test('A and B outlines retain the main region after isolated top pixels', () {
    const width = 96;
    const height = 112;
    final labels = Uint8List(width * height);
    for (var y = 20; y < 100; y++) {
      for (var x = 5; x < 89; x++) {
        labels[y * width + x] = (x - 5) ~/ 28 + (y < 60 ? 1 : 4);
      }
    }
    labels[5] = 1;
    labels[33] = 2;
    labels[5 * width + 5] = 1;
    labels[6 * width + 6] = 1;
    for (var y = 30; y < 35; y++) {
      for (var x = 15; x < 20; x++) {
        labels[y * width + x] = 0;
      }
    }
    final coverage = [
      for (var index = 0; index < 6; index++)
        RegionCoverage(
          name: String.fromCharCode(65 + index),
          tonguePixels: labels.where((value) => value == index + 1).length,
          coatingPixels: 0,
        ),
    ];
    final partition = PartitionResult(
      regions: labels,
      coverage: coverage,
      total: RegionCoverage(
        name: 'Total',
        tonguePixels: labels.where((value) => value != 0).length,
        coatingPixels: 0,
      ),
    );
    final before = Uint8List.fromList(labels);
    final outlines = TongueMaskVisualizer.extractRegionOutlines(
      width,
      height,
      partition,
    );
    expect(outlines.keys, unorderedEquals([0, 1, 2, 3, 4, 5]));
    expect(
      outlines[0]!.length,
      5,
    ); // Main component, hole, and three fragments.
    expect(outlines[1]!.length, 2);
    for (var region = 0; region < 6; region++) {
      var area = 0.0;
      for (final loop in outlines[region]!) {
        expect(loop.length, greaterThanOrEqualTo(3));
        for (var i = 0; i < loop.length; i++) {
          final a = loop[i];
          final b = loop[(i + 1) % loop.length];
          area += (a.x * b.y - b.x * a.y) * width * height / 2;
        }
      }
      // Holes have opposite winding and subtract from the enclosed area.
      expect(area, closeTo(coverage[region].tonguePixels, 1e-6));
      expect(
        outlines[region]!.any(
          (loop) => loop.any((point) => point.y >= 59 / height),
        ),
        isTrue,
      );
    }
    expect(labels, orderedEquals(before));
  });

  testWidgets(
    'Result and history zoom into an off-center tongue with aligned layers',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final photoRecorder = ui.PictureRecorder();
      const sourceTongue = Rect.fromLTRB(32, 64, 128, 240);
      ui.Canvas(photoRecorder)
        ..drawColor(Colors.blue, ui.BlendMode.src)
        ..drawRect(sourceTongue, ui.Paint()..color = Colors.pink);
      final overlayRecorder = ui.PictureRecorder();
      ui.Canvas(overlayRecorder).drawCircle(
        sourceTongue.center,
        6,
        ui.Paint()..color = const Color(0xFF22DD55),
      );
      final photoPicture = photoRecorder.endRecording();
      final overlayPicture = overlayRecorder.endRecording();
      final image = photoPicture.toImageSync(320, 320);
      final overlay = overlayPicture.toImageSync(320, 320);
      photoPicture.dispose();
      overlayPicture.dispose();
      addTearDown(image.dispose);
      addTearDown(overlay.dispose);
      final result = QuestionnaireRepository.createSampleResult(level: 2)
          .copyWith(
            tongueSegmentation: const TongueSegmentationModelOutput(
              contourPoints: [
                NormalizedPoint(0.1, 0.2),
                NormalizedPoint(0.4, 0.2),
                NormalizedPoint(0.4, 0.75),
                NormalizedPoint(0.1, 0.75),
              ],
            ),
          );
      final restored = AssessmentHistoryRepository.deserializeResult(
        AssessmentHistoryRepository.serializeResult(result),
      )!;
      final boundary = GlobalKey();
      final panelFinder = find.descendant(
        of: find.byType(TongueAnalyzedCanvasOverlay),
        matching: find.byType(AspectRatio),
      );
      final photoFinder = find.byWidgetPredicate(
        (widget) => widget is RawImage && identical(widget.image, image),
      );
      final overlayFinder = find.byWidgetPredicate(
        (widget) => widget is RawImage && identical(widget.image, overlay),
      );

      for (final history in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RepaintBoundary(
                key: boundary,
                child: BreathCareResultScreen(
                  key: ValueKey(history),
                  result: history ? restored : result,
                  historyEntry: history,
                  capturedImage: image,
                  coatingOnlyOverlayImage: overlay,
                  onBackToHome: () {},
                  onStartNewAssessment: () {},
                  onShowVisitGuidance: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TongueAnalyzedCanvasOverlay), findsNothing);
        expect(find.text('Mức độ'), findsOneWidget);
        await tester.tap(find.text('Nhấn để xem'));
        await tester.pumpAndSettle();
        expect(find.text('Thu gọn'), findsOneWidget);

        final panel = tester.getRect(panelFinder);
        final photoRect = tester.getRect(photoFinder);
        expect(tester.getRect(overlayFinder), photoRect);
        final scale = photoRect.width / 320;
        expect(photoRect.height / 320, closeTo(scale, 0.001));
        final tongueRect = Rect.fromLTWH(
          photoRect.left + sourceTongue.left * scale,
          photoRect.top + sourceTongue.top * scale,
          sourceTongue.width * scale,
          sourceTongue.height * scale,
        );
        expect(panel.contains(tongueRect.topLeft), isTrue);
        expect(panel.contains(tongueRect.bottomRight), isTrue);
        expect(tongueRect.height / panel.height, greaterThan(0.8));
        expect((panel.center - tongueRect.center).distance, lessThan(1));

        final render = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundary),
        );
        final rendered = render.toImageSync();
        final pixels = (await tester.runAsync(() => rendered.toByteData()))!;
        final center = render.globalToLocal(tongueRect.center);
        final offset =
            (center.dy.round() * rendered.width + center.dx.round()) * 4;
        expect(pixels.getUint32(offset), 0x22DD55FF);
        rendered.dispose();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Fullscreen photo, details, pinch, pan, save and share PNG', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    const channel = MethodChannel('com.example.mobileapp/tongue_export');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final downloads = <Uint8List>[];
    final shares = <Uint8List>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sharePng') {
        shares.add(call.arguments as Uint8List);
        return 'presented';
      }
      expect(call.method, 'savePng');
      downloads.add(call.arguments as Uint8List);
      return 'gallery';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const Color(0xffab6570), ui.BlendMode.src)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 240, 30),
        Paint()..color = Colors.blue,
      );
    final picture = recorder.endRecording();
    final photo = picture.toImageSync(240, 320);
    picture.dispose();
    addTearDown(photo.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                SizedBox(
                  width: 302,
                  child: TongueAnalyzedCanvasOverlay(
                    image: photo,
                    enableLayerSettings: true,
                    modelOutput: const TongueSegmentationModelOutput(),
                  ),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewer = find.byType(InteractiveViewer);
    final tools = find.byTooltip('Cài đặt hiển thị ảnh lưỡi');
    final more = find.byTooltip('Tùy chọn ảnh');
    final inlineSize = tester.getSize(viewer);
    expect(tools, findsNothing);
    expect(more, findsNothing);
    await tester.drag(viewer, const Offset(0, -75));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(viewer);
    await tester.pumpAndSettle();
    expect(tools, findsOneWidget);
    expect(more, findsOneWidget);
    expect(find.byTooltip('Đóng ảnh'), findsOneWidget);
    expect(tester.getSize(viewer).width, greaterThan(inlineSize.width));
    final transform = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    Future<void> selectAction(String title) async {
      await tester.tap(more);
      await tester.pumpAndSettle();
      for (final label in ['Chia sẻ', 'Lưu vào máy', 'Chi tiết']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text(title));
      if (title == 'Chi tiết') {
        await tester.pumpAndSettle();
      } else {
        // PNG encoding runs in the engine while the progress indicator spins.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await selectAction('Chi tiết');
    expect(find.text('Chi tiết ảnh'), findsOneWidget);
    expect(find.textContaining('240 × 320 px'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    final center = tester.getCenter(viewer);
    final left = await tester.startGesture(
      center - const Offset(30, 0),
      pointer: 1,
    );
    final right = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 2,
    );
    for (var d = 40.0; d <= 100; d += 10) {
      await left.moveTo(center - Offset(d, 0));
      await right.moveTo(center + Offset(d, 0));
      await tester.pump(const Duration(milliseconds: 25));
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(transform.value.getMaxScaleOnAxis(), greaterThan(1.5));
    final before = transform.value.getTranslation().x;
    await tester.timedDrag(
      viewer,
      const Offset(-48, 0),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(transform.value.getTranslation().x, lessThan(before));
    final beforeY = transform.value.getTranslation().y;
    await tester.timedDrag(
      viewer,
      const Offset(0, -54),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(transform.value.getTranslation().y, lessThan(beforeY));
    expect(scroll.offset, 0);
    await selectAction('Lưu vào máy');
    for (var i = 0; i < 100 && downloads.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(downloads, hasLength(1));
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(downloads.single);
      final png = (await codec.getNextFrame()).image;
      expect(png.width, 1536);
      expect(png.height, 2048);
      final pixels = (await png.toByteData())!;
      // The blue top strip is outside the zoomed crop. Toolbar must also be absent.
      expect(pixels.getUint32((10 * png.width + 10) * 4), 0xAB6570FF);
      expect(pixels.getUint32((150 * png.width + 1380) * 4), 0xAB6570FF);
      png.dispose();
      codec.dispose();
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã lưu ảnh vào thư viện'), findsOneWidget);
    await selectAction('Chia sẻ');
    for (var i = 0; i < 100 && shares.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(shares, hasLength(1));
    expect(shares.single, downloads.single);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đặt lại thu phóng'));
    await tester.pumpAndSettle();
    expect(transform.value.isIdentity(), isTrue);
    await tester.tap(find.byTooltip('Đóng ảnh'));
    await tester.pumpAndSettle();
    expect(more, findsNothing);
    expect(tools, findsNothing);
  });

  testWidgets(
    'Photo settings toggle layers independently and persist on reopening',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final picture = ui.PictureRecorder();
      ui.Canvas(picture).drawColor(const Color(0xFFAB6570), ui.BlendMode.src);
      final drawing = picture.endRecording();
      final image = drawing.toImageSync(240, 320);
      drawing.dispose();
      final overlay = image.clone();
      addTearDown(image.dispose);
      addTearDown(overlay.dispose);
      final boundary = GlobalKey();
      const output = TongueSegmentationModelOutput(
        contourPoints: [
          NormalizedPoint(.1, .1),
          NormalizedPoint(.9, .1),
          NormalizedPoint(.9, .9),
          NormalizedPoint(.1, .9),
        ],
        gridFrame: [
          NormalizedPoint(.06, .06),
          NormalizedPoint(.94, .06),
          NormalizedPoint(.94, .94),
          NormalizedPoint(.06, .94),
        ],
        dividerPolylines: [
          [NormalizedPoint(.35, .06), NormalizedPoint(.35, .94)],
          [NormalizedPoint(.65, .06), NormalizedPoint(.65, .94)],
          [NormalizedPoint(.06, .5), NormalizedPoint(.94, .5)],
        ],
        regions: [
          TongueRegionWTCI(
            regionIndex: 0,
            regionName: 'Gốc trái',
            isBackRegion: true,
            coatingCoveragePercentage: 75,
          ),
        ],
        regionCentroids: {'A': NormalizedPoint(0.5, 0.5)},
        regionOutlines: {
          0: [
            [
              NormalizedPoint(0.1, 0.1),
              NormalizedPoint(0.9, 0.1),
              NormalizedPoint(0.9, 0.9),
              NormalizedPoint(0.1, 0.9),
            ],
          ],
        },
        totalCoveragePercent: 75,
      );
      Future<void> mount() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: 360,
                    child: RepaintBoundary(
                      key: boundary,
                      child: TongueAnalyzedCanvasOverlay(
                        image: image,
                        overlay: overlay,
                        modelOutput: output,
                        showBoundingBox: true,
                        enableLayerSettings: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> toggle(String title, {String? color}) async {
        if (find.byTooltip('Cài đặt hiển thị ảnh lưỡi').evaluate().isEmpty) {
          await tester.tap(find.byType(InteractiveViewer));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'));
        await tester.pumpAndSettle();
        expect(find.byType(SwitchListTile), findsNWidgets(6));
        expect(find.text('Ảnh này chưa có dữ liệu'), findsNothing);
        final target = color == null ? find.text(title) : find.byTooltip(title);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        if (color != null) {
          await tester.tap(find.byTooltip(color));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.byTooltip('Đóng cài đặt'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Đóng cài đặt'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Đóng ảnh'));
        await tester.pumpAndSettle();
      }

      Future<ByteData> capture() async {
        final image =
            (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImageSync();
        final bytes = (await tester.runAsync(() => image.toByteData()))!;
        image.dispose();
        return bytes;
      }

      await mount();
      expect(find.byType(RawImage), findsNWidgets(2));
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Gốc trái 75.0%'), findsOneWidget);
      await toggle('Rêu lưỡi');
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.bySemanticsLabel('Gốc trái 75.0%'), findsOneWidget);
      final colors = (await capture()).buffer.asUint32List();
      expect(
        colors,
        contains(0xFF46DEFF),
      ); // Uniform yellow outline in RGBA bytes.
      await toggle('Tên vùng A–F');
      expect(find.bySemanticsLabel('75.0%'), findsOneWidget);
      expect(find.bySemanticsLabel('Gốc trái 75.0%'), findsNothing);
      await toggle('Tên vùng A–F');
      await toggle('Phần trăm độ phủ');
      expect(find.bySemanticsLabel('Gốc trái'), findsOneWidget);
      expect(find.textContaining('Độ phủ rêu ước tính'), findsNothing);
      expect(find.text('< 40%'), findsNothing);
      await toggle('Tên vùng A–F');
      expect(find.bySemanticsLabel('Gốc trái'), findsNothing);
      // The fixture has a solid rose background. Count non-background pixels
      // crossing the outline at x=10% or the first grid cut at x=35%.
      int strokes(ByteData data, double x) {
        var count = 0;
        final column = (358 * x).round() + 1;
        for (var y = 110; y < 200; y++) {
          for (var offset = -2; offset <= 2; offset++) {
            if (data.getUint32((y * 360 + column + offset) * 4) != 0xAB6570FF) {
              count++;
            }
          }
        }
        return count;
      }

      await toggle('Màu viền lưỡi', color: 'Xanh lá');
      await toggle('Màu khung bao (BBox)', color: 'Tím');
      await toggle('Màu lưới A–F', color: 'Cam');
      final changed = await capture();
      // These positions cross the left side of the contour, frame and first cut.
      int countColor(ByteData data, double x, int rgba) {
        final column = (358 * x).round() + 1;
        var count = 0;
        for (var y = 110; y < 200; y++) {
          for (var dx = -2; dx <= 2; dx++) {
            if (data.getUint32((y * 360 + column + dx) * 4) == rgba) count++;
          }
        }
        return count;
      }

      expect(countColor(changed, .1, 0x32FF96FF), greaterThan(0));
      expect(countColor(changed, .06, 0xBB86FCFF), greaterThan(0));
      expect(countColor(changed, .35, 0xFF931EFF), greaterThan(0));
      await toggle('Khung bao (BBox)');
      final noFrame = await capture();
      expect(strokes(noFrame, .06), 0);
      expect(strokes(noFrame, .1), greaterThan(0));
      expect(strokes(noFrame, .35), greaterThan(0));
      await toggle('Viền lưỡi');
      final gridOnly = await capture();
      expect(strokes(gridOnly, .1), 0);
      expect(strokes(gridOnly, .35), greaterThan(0));
      await toggle('Lưới chia vùng A–F');
      expect(strokes(await capture(), .35), 0);
      await toggle('Viền lưỡi');
      final borderOnly = await capture();
      expect(strokes(borderOnly, .1), greaterThan(0));
      expect(strokes(borderOnly, .35), 0);
      await tester.pumpWidget(const SizedBox());
      await mount();
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.textContaining('Độ phủ rêu ước tính'), findsNothing);
      final restored = await capture();
      expect(strokes(restored, .35), 0);
      expect(strokes(restored, .06), 0);
      expect(countColor(restored, .1, 0x32FF96FF), greaterThan(0));
      await toggle('Khung bao (BBox)');
      final frameOnlyWithOutline = await capture();
      expect(strokes(frameOnlyWithOutline, .35), 0);
      expect(countColor(frameOnlyWithOutline, .06, 0xBB86FCFF), greaterThan(0));
      await toggle('Hiện tất cả');
      expect(find.byType(RawImage), findsNWidgets(2));
      expect(find.bySemanticsLabel('Gốc trái 75.0%'), findsOneWidget);
      expect(find.textContaining('Độ phủ rêu ước tính'), findsOneWidget);
      expect(strokes(await capture(), .35), greaterThan(0));
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Layer controls remain reachable at 2x text on a small display', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(Colors.pink, ui.BlendMode.src);
    final picture = recorder.endRecording();
    final photo = picture.toImageSync(240, 320);
    picture.dispose();
    addTearDown(photo.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TongueAnalyzedCanvasOverlay(
              image: photo,
              enableLayerSettings: true,
              showBoundingBox: true,
              modelOutput: const TongueSegmentationModelOutput(
                contourPoints: [
                  NormalizedPoint(.2, .2),
                  NormalizedPoint(.8, .2),
                  NormalizedPoint(.5, .8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InteractiveViewer));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh này chưa có dữ liệu'), findsNWidgets(4));
    final outline = find.text('Viền lưỡi');
    await tester.ensureVisible(outline);
    await tester.pumpAndSettle();
    await tester.tap(outline);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Viền lưỡi'),
          )
          .value,
      isFalse,
    );
    await tester.ensureVisible(find.text('Hiện tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hiện tất cả'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Viền lưỡi'),
          )
          .value,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
