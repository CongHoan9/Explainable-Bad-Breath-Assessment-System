import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/engine/vision/chay_mo_hinh_onnx.dart';
import 'package:mobileapp/engine/vision/phan_loai_mau_reu_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/model/du_lieu_mau_reu_luoi.dart';

/// Run this separate test target on an Android emulator; not the app entrypoint.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final runner = _CheckedRunner();
  final image = RgbImage(
    width: 32,
    height: 32,
    pixels: Int32List(32 * 32)..fillRange(0, 32 * 32, 0xffb06060),
  );
  final masks = TongueMasks(
    width: 32,
    height: 32,
    labels: Uint8List(32 * 32)..fillRange(0, 32 * 32, 2),
  );
  final result = await const TongueCoatingColorModel().estimate(
    image,
    masks,
    loadModel: () async {
      runner.delegate = await MethodChannelOnnxTensorRunner.loadFromAsset(
        assetPath: TongueCoatingColorModel.assetPath,
        inputSize: TongueCoatingColorModel.inputSize,
      );
      return runner;
    },
  );
  final passed =
      runner.compared && result.status != CoatingColorStatus.unavailable;
  final summary = jsonEncode({
    'passed': passed,
    'native_cpu_reference_compared': runner.compared,
    'max_logit_error': runner.maxError,
    'result': result.toJson(),
  });
  debugPrint('COATING_COLOR_DEVICE_CHECK $summary');
  runApp(
    MaterialApp(
      home: Scaffold(body: SafeArea(child: Text(summary))),
    ),
  );
}

class _CheckedRunner extends TensorRunner {
  TensorRunner? delegate;
  var compared = false;
  var maxError = 0.0;

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final actual = await delegate!.run(values, shape);
    // ONNX Runtime CPU reference on the identical RGB input and model bytes.
    const expected = [
      -3.0613913536071777,
      -3.0947225093841553,
      .8784223794937134,
      .8576846122741699,
    ];
    if (actual.values.length != expected.length ||
        actual.shape.toString() != [1, 4].toString()) {
      throw StateError('Unexpected Android model output shape');
    }
    for (var i = 0; i < expected.length; i++) {
      final error = (actual.values[i] - expected[i]).abs();
      if (!error.isFinite || error > .002) {
        throw StateError('Android logit differs from CPU reference');
      }
      if (error > maxError) maxError = error;
    }
    compared = true;
    return actual;
  }

  @override
  void close() => delegate?.close();
}
