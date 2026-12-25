import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/engine/vision/dau_vao_mau_reu_luoi.dart';
import 'package:mobileapp/engine/vision/phan_loai_mau_reu_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/engine/tinh_diem_va_tu_van.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/ui/man_hinh_ket_qua.dart';

TensorData output(List<double> values) => TensorData(
  values: Float32List.fromList(values),
  shape: Int32List.fromList([1, values.length]),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const thresholds = [.5, .3, .45, .35];
  final manifest = File(TongueCoatingColorModel.manifestPath)
      .readAsStringSync();

  test('White and yellow can coexist without treating logits as softmax', () {
    final result = TongueCoatingColorModel.decode(
      output([-5, -5, 3, 3]),
      thresholds,
    );
    expect(result.status, CoatingColorStatus.estimated);
    expect(result.colors, ['white', 'yellow']);
    expect(result.displayLabel, 'Trắng, Vàng');
  });

  test('Below threshold is uncertain and never means no coating', () {
    final result = TongueCoatingColorModel.decode(
      output([-5, -5, -5, -5]),
      thresholds,
    );
    expect(result.status, CoatingColorStatus.uncertain);
    expect(result.storageValue, 'uncertain');
  });

  test('Borderline scores and unsupported mixes stay uncertain', () {
    expect(
      TongueCoatingColorModel.decode(
        output([0, -5, -5, -5]),
        thresholds,
      ).status,
      CoatingColorStatus.uncertain,
    );
    expect(
      TongueCoatingColorModel.decode(output([5, 5, -5, 5]), thresholds).status,
      CoatingColorStatus.uncertain,
    );
  });

  test('Malformed tensor and nonfinite values cannot become colors', () {
    expect(
      TongueCoatingColorModel.decode(output([1, 2]), thresholds).status,
      CoatingColorStatus.unavailable,
    );
    expect(
      TongueCoatingColorModel.decode(
        output([double.nan, 1, 2, 3]),
        thresholds,
      ).status,
      CoatingColorStatus.unavailable,
    );
  });

  final fixture = jsonDecode(
    File('test/fixtures/coating_color_pillow.json').readAsStringSync(),
  ) as Map;
  for (final item in fixture['cases'] as List) {
    final width = item['width'] as int, height = item['height'] as int;
    final crop = item['crop_to_tongue'] as bool;
    test('Input matches Pillow reference $width x $height crop=$crop', () {
      final pixels = Int32List(width * height);
      final labels = Uint8List(pixels.length);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          pixels[y * width + x] =
              0xff000000 |
              (((x * 3 + y * 5) % 256) << 16) |
              (((x * 11 + y * 2) % 256) << 8) |
              ((x * 7 + y * 13) % 256);
          if (x >= width ~/ 5 &&
              x < width * 4 ~/ 5 &&
              y >= height ~/ 7 &&
              y < height * 6 ~/ 7) {
            labels[y * width + x] = 1;
          }
        }
      }
      final tensor = TongueCoatingColorInput.prepare(
        RgbImage(width: width, height: height, pixels: pixels),
        TongueMasks(width: width, height: height, labels: labels),
        cropToTongue: crop,
      );
      const mean = [.485, .456, .406], std = [.229, .224, .225];
      const plane = 224 * 224;
      final rgb = Uint8List(plane * 3);
      for (var i = 0; i < plane; i++) {
        for (var c = 0; c < 3; c++) {
          rgb[i * 3 + c] = ((tensor[c * plane + i] * std[c] + mean[c]) * 255)
              .round()
              .clamp(0, 255);
        }
      }
      expect(sha256.convert(rgb).toString(), item['rgb_sha256']);
    });
  }

  final image = RgbImage(
    width: 32,
    height: 32,
    pixels: Int32List(32 * 32)..fillRange(0, 32 * 32, 0xffb06060),
  );
  TongueMasks masks(int label) => TongueMasks(
    width: 32,
    height: 32,
    labels: Uint8List(32 * 32)..fillRange(0, 32 * 32, label),
  );

  test('Runs once on the masked whole tongue and releases its model', () async {
    final runner = _ColorRunner();
    final result = await const TongueCoatingColorModel().estimate(
      image,
      masks(2),
      loadModel: () async => runner,
      loadManifest: () async => manifest,
    );
    expect(result.colors, ['white']);
    expect(result.status, CoatingColorStatus.estimated);
    expect(runner.runs, 1);
    expect(runner.closed, isTrue);
  });

  test(
    'No coating candidate does not invoke a color model or invent white',
    () async {
      var loaded = false;
      final result = await const TongueCoatingColorModel().estimate(
        image,
        masks(1),
        loadModel: () async {
          loaded = true;
          return _ColorRunner();
        },
        loadManifest: () async => manifest,
      );
      expect(loaded, isFalse);
      expect(result.status, CoatingColorStatus.uncertain);
      expect(result.colors, isEmpty);
    },
  );

  test('Model failure is isolated and still closes a loaded session', () async {
    final runner = _ColorRunner(fail: true);
    final result = await const TongueCoatingColorModel().estimate(
      image,
      masks(2),
      loadModel: () async => runner,
      loadManifest: () async => manifest,
    );
    expect(result.status, CoatingColorStatus.unavailable);
    expect(runner.closed, isTrue);
  });

  test(
    'Wrong manifest cannot run a model with shuffled class labels',
    () async {
      final wrong = jsonDecode(manifest) as Map;
      wrong['output']['labels'] = ['white', 'yellow', 'black', 'grey'];
      var loaded = false;
      final result = await const TongueCoatingColorModel().estimate(
        image,
        masks(2),
        loadModel: () async {
          loaded = true;
          return _ColorRunner();
        },
        loadManifest: () async => jsonEncode(wrong),
      );
      expect(result.status, CoatingColorStatus.unavailable);
      expect(loaded, isFalse);
    },
  );

  const color = TongueCoatingColor(
    status: CoatingColorStatus.estimated,
    colors: ['white', 'yellow'],
    scores: {'white': .9, 'yellow': .8},
  );
  const expert = TonguExpertEstimate(47.25, 'light_yellow');

  test(
    'TonguExpert reads both outputs, masks background and closes the session',
    () async {
      final runner = _ExpertRunner();
      final mask = masks(2);
      mask.labels[0] = 0;
      mask.labels[31] = 1;
      final result = await TonguExpertModel.estimate(
        image,
        mask,
        loadModel: () async => runner,
      );
      expect(result?.coverage, expert.coverage);
      expect(result?.color, expert.color);
      expect(runner.closed, isTrue);
      expect(TonguExpertModel.decode(output([25, .8, .1, .1]))?.color, 'white');
      expect(
        TonguExpertModel.decode(output([25, .1, .1, .8]))?.color,
        'yellow',
      );
    },
  );

  test(
    'Invalid, missing and unsupported results leave TonguExpert empty',
    () async {
      for (final values in <List<double>>[
        [45],
        [101, .8, .1, .1],
        [45, .1, double.nan, .9],
        [45, .1, .2, .3],
      ]) {
        expect(TonguExpertModel.decode(output(values)), isNull);
      }
      expect(
        TonguExpertEstimate.fromJson({'coverage': -1, 'color': 'yellow'}),
        isNull,
      );
      expect(
        TonguExpertEstimate.fromJson({'coverage': 35, 'color': 'grey'}),
        isNull,
      );
      expect(
        await TonguExpertModel.estimate(
          image,
          masks(1),
          loadModel: () async => fail('No coating pixels'),
        ),
        isNull,
      );
      expect(
        await TonguExpertModel.estimate(
          image,
          masks(2),
          loadModel: () async => throw PlatformException(code: 'missing'),
        ),
        isNull,
      );
    },
  );

  test(
    'Color survives history serialization and leaves risk scores unchanged',
    () {
      final original = WeightedAssessment.evaluate(
        tongue: const TongueSegmentationModelOutput(
          posteriorCoveragePercent: 50,
        ),
        answers: {},
      );
      final result = WeightedAssessment.evaluate(
        tongue: const TongueSegmentationModelOutput(
          posteriorCoveragePercent: 50,
          coatingColorEstimate: color,
          tongueExpert: expert,
        ),
        answers: {},
      );
      expect(result.imageRiskScore, original.imageRiskScore);
      expect(result.severityLevel, original.severityLevel);
      expect(result.coatingColor, 'white,yellow');
      final restored = AssessmentHistoryRepository.deserializeResult(
        AssessmentHistoryRepository.serializeResult(result),
      )!;
      expect(
        restored.tongueSegmentation!.coatingColorEstimate!.displayLabel,
        'Trắng, Vàng',
      );
      expect(
        restored.tongueSegmentation!.coatingColorEstimate!.scores,
        color.scores,
      );
      expect(
        restored.tongueSegmentation!.tongueExpert?.toJson(),
        expert.toJson(),
      );
      expect(restored.tongueSegmentation!.posteriorCoveragePercent, 50);
    },
  );

  test('Legacy history and malformed colors remain readable', () {
    final legacy = WeightedAssessment.evaluate(
      tongue: const TongueSegmentationModelOutput(),
      answers: {},
    );
    final encoded = jsonDecode(
      AssessmentHistoryRepository.serializeResult(legacy),
    ) as Map<String, dynamic>;
    (encoded['tongueSegmentation'] as Map).remove('coatingColorEstimate');
    expect(
      AssessmentHistoryRepository.deserializeResult(jsonEncode(encoded))!
          .tongueSegmentation!
          .coatingColorEstimate,
      isNull,
    );
    expect(
      TongueCoatingColor.fromJson({
        'status': 'estimated',
        'colors': ['purple'],
        'scores': {},
      }),
      isNull,
    );
    expect(
      TongueCoatingColor.fromJson({
        'status': 'estimated',
        'colors': ['white'],
        'scores': {'white': double.nan},
      }),
      isNull,
    );
  });

  testWidgets('Only coverage and regions appear in new and restored results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final regions = List.generate(
      6,
      (i) => TongueRegionWTCI(
        regionIndex: i,
        regionName: 'Vùng ${'ABCDEF'[i]}',
        isBackRegion: i < 3,
        coatingCoveragePercentage: 63.7 + i,
      ),
    );
    final assessed = WeightedAssessment.evaluate(
      tongue: TongueSegmentationModelOutput(
        regions: regions,
        totalCoveragePercent: 66.9,
        coatingColorEstimate: color,
        tongueExpert: expert,
      ),
      answers: {},
    );
    final restored = AssessmentHistoryRepository.deserializeResult(
      AssessmentHistoryRepository.serializeResult(assessed),
    )!;
    for (final history in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareResultScreen(
              key: ValueKey(history),
              result: history ? restored : assessed,
              historyEntry: history,
              onBackToHome: () {},
              onStartNewAssessment: () {},
              onShowVisitGuidance: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem dữ liệu đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Màu rêu lưỡi (ước tính)'), findsNothing);
      expect(find.textContaining('TonguExpert'), findsNothing);
      expect(find.text('Trắng, Vàng'), findsNothing);
      expect(find.textContaining('47.3%'), findsNothing);
      expect(find.text('Rêu lưỡi theo từng vùng'), findsOneWidget);
      expect(find.text('Toàn lưỡi 66.9%'), findsOneWidget);
      for (final region in regions) {
        expect(find.text(region.regionName), findsOneWidget);
        expect(
          find.text('${region.coatingCoveragePercentage.toStringAsFixed(1)}%'),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Color estimates alone do not open an empty analysis panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreathCareResultScreen(
            result: FullAssessmentResult(
              tongueSegmentation: const TongueSegmentationModelOutput(
                coatingColorEstimate: color,
                tongueExpert: expert,
              ),
            ),
            historyEntry: true,
            onBackToHome: () {},
            onStartNewAssessment: () {},
            onShowVisitGuidance: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có ảnh phân tích'), findsOneWidget);
    expect(find.text('Xem dữ liệu đã lưu'), findsNothing);
    expect(find.text('Nhấn để xem'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _ExpertRunner extends TensorRunner {
  bool closed = false;

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    const plane = 192 * 192;
    expect(shape, [1, 3, 192, 192]);
    expect(values.length, plane * 3);
    expect(values.first, 0);
    expect(values[191], closeTo(176 / 255, 1e-6));
    expect(values[plane + 191], closeTo(96 / 255, 1e-6));
    expect(values[2 * plane + 191], closeTo(96 / 255, 1e-6));
    return output([47.25, .1, .8, .1]);
  }

  @override
  void close() => closed = true;
}

class _ColorRunner extends TensorRunner {
  _ColorRunner({this.fail = false});
  final bool fail;
  var runs = 0;
  var closed = false;

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    runs++;
    expect(shape, [1, 3, 224, 224]);
    expect(values.length, 3 * 224 * 224);
    expect(values.every((value) => value.isFinite), isTrue);
    if (fail) throw PlatformException(code: 'test-inference-failure');
    return output([-5, -5, 4, -5]);
  }

  @override
  void close() => closed = true;
}
