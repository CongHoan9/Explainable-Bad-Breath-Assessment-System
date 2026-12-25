import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import '../data/bo_nho_anh_tam.dart';
import '../engine/vision/quet_luoi_truc_tiep.dart';
import '../engine/vision/chay_mo_hinh_onnx.dart';
import '../engine/vision/danh_gia_anh_sau_chup_onnx.dart';
import '../engine/vision/kieu_du_lieu_thi_giac.dart';
import '../engine/vision/can_chinh_anh_luoi.dart';
import '../model/du_lieu_bang_hoi.dart';
import 'components/hieu_ung_mo_man_hinh.dart';
import 'components/lop_phu_phan_tich_luoi.dart';
import 'theme/giao_dien_chung.dart';

enum CameraStage { guide, capture, analyzing, adjust, confirmation }

/// Màu hướng dẫn độc lập với điều kiện cho phép tự chụp.
enum CameraGuideSignal {
  ready(Colors.white),
  detected(Color(0xFF4ADE80)),
  unclear(Color(0xFFFFD740)),
  missing(Color(0xFFFF7373));

  const CameraGuideSignal(this.color);
  final Color color;

  static CameraGuideSignal fromScan(
    LiveTongueStatus status, {
    required bool hasCandidate,
    required Duration elapsed,
    required bool initial,
  }) {
    if (status == LiveTongueStatus.searching) {
      if (hasCandidate) return unclear;
      if (initial && elapsed < const Duration(seconds: 2)) return ready;
      return missing;
    }
    return status == LiveTongueStatus.steady ||
            status == LiveTongueStatus.capture
        ? detected
        : unclear;
  }
}

/// Hướng dẫn chụp, nhận diện lưỡi và cho chỉnh hướng trước khi chọn người.
class BreathCareCameraScreen extends StatefulWidget {
  final VoidCallback onBackToHome;
  final ValueChanged<RecognizedTongueCapture> onProceedToQuiz;
  final Future<XFile?> Function() pickPhoto;
  final Future<TongueRecognition> Function(Uint8List) recognizePhoto;

  const BreathCareCameraScreen({
    super.key,
    required this.onBackToHome,
    required this.onProceedToQuiz,
    this.pickPhoto = _pickGalleryPhoto,
    this.recognizePhoto = OnnxTonguePostCaptureEvaluator.recognizePhoto,
  });

  static Future<XFile?> _pickGalleryPhoto() => ImagePicker().pickImage(
    source: ImageSource.gallery,
    requestFullMetadata: false,
  );

  @override
  State<BreathCareCameraScreen> createState() => _BreathCareCameraScreenState();
}

class _BreathCareCameraScreenState extends State<BreathCareCameraScreen>
    with WidgetsBindingObserver {
  static const _cameraChannel = MethodChannel('com.example.mobileapp/camera');
  CameraStage _stage = CameraStage.capture;
  RecognizedTongueCapture? _pendingCapture;
  TongueLandmarks? _initialAxis;
  bool _orientationChecked = false;
  ui.Image? _unrecognized;
  int _retryDegrees = 0;
  bool _markingAxis = false;
  bool _markPosteriorLine = false;
  NormalizedPoint? _secondPosterior;
  bool _aligningAxis = false;
  PixelPoint? _markedBase;
  NormalizedPoint? _markedBaseOnPhoto;
  String? _axisIssue;
  CameraController? _cameraController;
  List<CameraDescription> _cameras = const [];
  late Future<void> _cameraWork;
  static Future<void> _previousCameraWork = Future<void>.value();
  bool _isFrontCamera = true;
  bool _cameraUnavailable = false;
  bool _cameraOpening = false;
  bool _isTakingPhoto = false;
  bool _hasFlash = false;
  bool _flashOn = false;
  bool _changingFlash = false;
  String? _photoIssue;
  int _cameraRequest = 0;
  int _photoRequest = 0;
  final _scanClock = Stopwatch()..start();
  var _scanGate = LiveTongueGate();
  bool _scanning = false;
  final _latestFrame = LatestScanFrame<CameraImage>();
  int _scanEpoch = 0;
  bool _autoCapture = true;
  Duration _retryAfter = Duration.zero;
  Duration _focusAfter = Duration.zero;
  int _failedShots = 0;
  bool _liveUnavailable = false;
  bool _guideOpen = false;
  Size _viewport = Size.zero;
  Rect? _liveBox;
  LiveTongueStatus _liveStatus = LiveTongueStatus.searching;
  CameraGuideSignal _signal = CameraGuideSignal.ready;
  Duration? _firstScan;

  @override
  void initState() {
    super.initState();
    _cameraWork = _previousCameraWork;
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _photoRequest++;
    _closeCamera();
    _previousCameraWork = _cameraWork;
    _pendingCapture?.dispose();
    _unrecognized?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      setState(_closeCamera);
    } else if (state == AppLifecycleState.resumed) {
      _openCamera();
    }
  }

  void _closeCamera() {
    _cameraRequest++;
    _cameraOpening = false;
    _hasFlash = false;
    _flashOn = false;
    _changingFlash = false;
    _resetScan();
    final current = _cameraController;
    _cameraController = null;
    if (current != null) {
      _cameraWork = _cameraWork.then((_) => _disposeController(current));
    }
  }

  Future<void> _disposeController(CameraController controller) async {
    try {
      await controller.dispose();
    } catch (error) {
      debugPrint('Camera cleanup failed: $error');
    }
  }

  void _resetScan() {
    _scanEpoch++;
    _latestFrame.clear();
    _scanGate.reset();
    _liveBox = null;
    _liveStatus = LiveTongueStatus.searching;
    _signal = CameraGuideSignal.ready;
    _firstScan = null;
  }

  void _openCamera() {
    if (!mounted ||
        _stage != CameraStage.capture ||
        _isTakingPhoto ||
        _cameraOpening ||
        _cameraController != null) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;

    final request = ++_cameraRequest;
    unawaited(TonguePipelineRepository.prepareLiveScan());
    setState(() => _cameraOpening = true);
    _cameraWork = _cameraWork.then((_) async {
      if (!mounted || request != _cameraRequest) return;
      CameraController? candidate;
      try {
        if (_cameras.isEmpty) _cameras = await availableCameras();
        if (!mounted || request != _cameraRequest) return;
        if (_cameras.isEmpty) {
          setState(() => _cameraUnavailable = true);
          return;
        }
        final desiredDirection = _isFrontCamera
            ? CameraLensDirection.front
            : CameraLensDirection.back;
        final camera = _cameras.firstWhere(
          (camera) => camera.lensDirection == desiredDirection,
          orElse: () => _cameras.first,
        );
        candidate = CameraController(
          camera,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
              ? ImageFormatGroup.bgra8888
              : ImageFormatGroup.yuv420,
        );
        await candidate.initialize();
        if (candidate.supportsImageStreaming()) {
          await candidate.lockCaptureOrientation(DeviceOrientation.portraitUp);
        }
        if (!mounted || request != _cameraRequest) return;
        final controller = candidate;
        final flashCheck = _cameraHasFlash(camera);
        try {
          await controller.setFlashMode(FlashMode.off);
        } on CameraException catch (error) {
          debugPrint('Could not reset camera flash: ${error.code}');
        }
        if (!mounted || request != _cameraRequest) return;
        final hasFlash = await flashCheck;
        if (!mounted || request != _cameraRequest) return;
        var liveAvailable = false;
        try {
          if (controller.supportsImageStreaming()) {
            await controller.startImageStream(
              (frame) => unawaited(_scanFrame(controller, frame)),
            );
            liveAvailable = true;
          }
        } catch (error) {
          debugPrint('Could not start tongue scan: $error');
        }
        if (!mounted || request != _cameraRequest) return;
        setState(() {
          _scanGate = LiveTongueGate();
          _cameraController = candidate;
          _isFrontCamera = camera.lensDirection == CameraLensDirection.front;
          _cameraUnavailable = false;
          _liveUnavailable = !liveAvailable;
          _hasFlash = hasFlash;
        });
        candidate = null;
      } catch (error) {
        if (mounted && request == _cameraRequest) {
          debugPrint('Could not initialize camera: $error');
          setState(() => _cameraUnavailable = true);
        }
      } finally {
        if (candidate != null) await _disposeController(candidate);
        if (mounted && request == _cameraRequest) {
          setState(() => _cameraOpening = false);
        }
      }
    });
  }

  Future<bool> _cameraHasFlash(CameraDescription camera) async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return camera.lensDirection == CameraLensDirection.back;
    }
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _cameraChannel.invokeMethod<bool>('hasFlash', {
            'cameraId': camera.name,
          }) ??
          false;
    } on PlatformException catch (error) {
      debugPrint('Could not read flash availability: ${error.code}');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void _toggleFlash() {
    final camera = _cameraController;
    if (camera == null || !_hasFlash || _changingFlash || _isTakingPhoto) {
      return;
    }
    final enable = !_flashOn;
    setState(() {
      _changingFlash = true;
      _resetScan();
    });
    _cameraWork = _cameraWork.then((_) async {
      if (!mounted || !identical(camera, _cameraController)) return;
      try {
        await camera.setFlashMode(enable ? FlashMode.always : FlashMode.off);
        if (mounted && identical(camera, _cameraController)) {
          setState(() => _flashOn = enable);
        }
      } catch (error) {
        if (mounted && identical(camera, _cameraController)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Không thể đổi chế độ flash.'))),
          );
        }
      } finally {
        if (mounted && identical(camera, _cameraController)) {
          setState(() => _changingFlash = false);
        }
      }
    });
  }

  // Kiểm tra khung hình trực tiếp để hướng dẫn căn máy và tự chụp.
  Future<void> _scanFrame(
    CameraController camera,
    CameraImage frame, {
    Duration? received,
  }) async {
    final epoch = _scanEpoch;
    bool isCurrent() =>
        mounted &&
        epoch == _scanEpoch &&
        identical(camera, _cameraController) &&
        _stage == CameraStage.capture &&
        !_isTakingPhoto &&
        !_changingFlash &&
        !_guideOpen &&
        _autoCapture &&
        !_liveUnavailable;
    final now = received ?? _scanClock.elapsed;
    if (now < _retryAfter || !isCurrent() || _viewport.isEmpty) return;
    if (_scanning) {
      _latestFrame.offer(frame, now);
      return;
    }
    _scanning = true;
    final started = _scanClock.elapsed;
    final viewport = _viewport;
    try {
      final android = defaultTargetPlatform == TargetPlatform.android;
      final rotation = android ? camera.description.sensorOrientation : 0;
      final image = decodeLiveTongueFrame(
        frame,
        rotation: rotation,
        mode: _scanGate.mode,
      );
      final imageSize = Size(image.width.toDouble(), image.height.toDouble());
      final mirror =
          android &&
          camera.description.lensDirection == CameraLensDirection.front;
      Rect project(Detection result) =>
          liveTongueBox(result, imageSize, viewport, mirror: mirror);
      final guide = liveTongueGuide(viewport);
      // Trong 50 ms, dùng U-Net trên ảnh mới để xác nhận vị trí YOLO trước đó.
      // Khi hai vùng không khớp, tìm lại lưỡi trên chính ảnh mới.
      final reference = _scanGate.takeReference(now, imageSize, viewport);
      Detection? verifiedSurface;
      if (reference != null) {
        final surface = await TonguePipelineRepository.confirmLiveTongue(
          image,
          reference,
        );
        if (!isCurrent()) return;
        if (surface != null && _scanGate.matchesAnchor(project(surface))) {
          verifiedSurface = surface;
        }
      }
      final detection =
          verifiedSurface ??
          await TonguePipelineRepository.detectLiveTongue(
            image,
            preferred: (candidate) => _scanGate.fitsGuide(
              project(candidate),
              guide,
              candidate.confidence,
            ),
          );
      if (!isCurrent()) return;
      if (_viewport != viewport) {
        setState(_resetScan);
        return;
      }
      final detectionTime = _scanClock.elapsed - started;
      final confidence = detection?.confidence ?? 0;
      var box = detection == null ? null : project(detection);
      var status = _scanGate.check(box, guide, confidence, now);
      if (status == LiveTongueStatus.searching) box = null;
      if (detection != null &&
          (status == LiveTongueStatus.steady ||
              status == LiveTongueStatus.capture)) {
        final issue = livePhotoIssue(image, detection.box);
        if (issue != null) {
          status = issue;
          _scanGate.reset();
        } else if (status == LiveTongueStatus.steady) {
          _scanGate.rememberDetection(detection, imageSize, viewport);
        }
        if (now >= _focusAfter &&
            camera.value.focusPointSupported &&
            issue == LiveTongueStatus.blurry) {
          _focusAfter = now + const Duration(seconds: 2);
          final center = box!.center;
          try {
            await camera.setFocusPoint(
              Offset(
                (center.dx / viewport.width).clamp(0.0, 1.0),
                (center.dy / viewport.height).clamp(0.0, 1.0),
              ),
            );
          } on CameraException catch (e) {
            debugPrint('Focus unavailable: ${e.code}');
          }
          if (!isCurrent()) return;
        }
      }
      if (status == LiveTongueStatus.capture && detection != null) {
        final surface =
            verifiedSurface ??
            await TonguePipelineRepository.confirmLiveTongue(image, detection);
        if (!isCurrent()) return;
        if (_viewport != viewport ||
            _scanClock.elapsed - now > LiveTongueGate.maxSampleGap) {
          setState(_resetScan);
          return;
        }
        box = surface == null ? null : project(surface);
        status = _scanGate.confirmSurface(box, guide, confidence);
        if (status == LiveTongueStatus.capture) {
          unawaited(_captureAutomatically(camera, _scanGate.firstFrame!));
          return;
        }
      }
      _scanGate.recordDetectionTime(detectionTime);
      final signal = CameraGuideSignal.fromScan(
        status,
        hasCandidate: detection != null,
        elapsed: now - (_firstScan ??= now),
        initial: _signal == CameraGuideSignal.ready,
      );
      if (signal != _signal ||
          box != _liveBox ||
          status != _liveStatus ||
          status == LiveTongueStatus.steady ||
          _photoIssue != null) {
        setState(() {
          _signal = signal;
          _liveBox = box;
          _liveStatus = status;
          _photoIssue = null;
        });
      }
    } catch (error) {
      if (!isCurrent()) return;
      debugPrint('Live tongue scan unavailable: $error');
      setState(() {
        _liveUnavailable = true;
        _resetScan();
      });
    } finally {
      _scanning = false;
      final next = _latestFrame.take(_scanClock.elapsed);
      if (next != null && isCurrent() && _viewport == viewport) {
        unawaited(_scanFrame(camera, next.frame, received: next.received));
      }
    }
  }

  String get _alignMessage {
    if (_liveBox == null || _viewport.isEmpty) {
      return 'Đưa cả gốc và đầu lưỡi vào khung.';
    }
    final delta = _liveBox!.center - liveTongueGuide(_viewport).center;
    final direction = delta.dx.abs() > delta.dy.abs()
        ? (delta.dx < 0 ? 'sang phải →' : 'sang trái ←')
        : (delta.dy < 0 ? 'xuống dưới ↓' : 'lên trên ↑');
    return 'Lưỡi lệch khung. Dịch lưỡi $direction';
  }

  Color get _statusColor =>
      _photoIssue == null ? _signal.color : CameraGuideSignal.missing.color;

  String get _captureMessage {
    if (_isTakingPhoto) return 'Đang chụp ảnh…';
    if (_photoIssue != null) return _photoIssue!;
    if (!_cameraOpening && (_cameraUnavailable || _liveUnavailable)) {
      return 'Tự chụp chưa khả dụng. Hãy thử lại hoặc tải ảnh lên.';
    }
    if (!_autoCapture) {
      return 'Tự chụp đang tạm dừng. Bật lại để tiếp tục.';
    }
    if (_signal == CameraGuideSignal.ready) {
      return 'Đặt lưỡi vào giữa khung màu trắng.';
    }
    return switch (_liveStatus) {
      LiveTongueStatus.searching =>
        _signal == CameraGuideSignal.unclear
            ? 'Chưa thấy rõ lưỡi. Đưa toàn bộ lưỡi vào khung.'
            : 'Không thấy lưỡi. Đặt lại lưỡi vào giữa khung.',
      LiveTongueStatus.moving => 'Máy đang rung. Giữ yên để tự chụp.',
      LiveTongueStatus.farther => 'Quá gần. Lùi máy để thấy trọn viền lưỡi.',
      LiveTongueStatus.dark => 'Ảnh quá tối. Quay về nơi có ánh sáng đều.',
      LiveTongueStatus.bright => 'Quá sáng. Tránh nguồn sáng trực tiếp.',
      LiveTongueStatus.glare =>
        'Bề mặt bị lóa. Tắt flash hoặc đổi góc chiếu sáng.',
      LiveTongueStatus.blurry => 'Ảnh chưa nét. Giữ yên để máy lấy nét.',
      LiveTongueStatus.align => _alignMessage,
      LiveTongueStatus.closer => 'Đưa lưỡi ra thêm hoặc dịch máy lại gần.',
      LiveTongueStatus.steady ||
      LiveTongueStatus.capture => 'Đã thấy rõ lưỡi. Giữ yên để tự chụp.',
    };
  }

  void _switchCamera() {
    if (_cameraOpening ||
        _isTakingPhoto ||
        _changingFlash ||
        !_cameras.any(
          (camera) =>
              camera.lensDirection ==
              (_isFrontCamera
                  ? CameraLensDirection.back
                  : CameraLensDirection.front),
        )) {
      return;
    }
    setState(() {
      _isFrontCamera = !_isFrontCamera;
      _closeCamera();
    });
    _openCamera();
  }

  // Chỉ gọi khi khung hình đã vượt qua kiểm tra chất lượng và độ ổn định.
  Future<void> _captureAutomatically(
    CameraController camera,
    Duration firstFrame,
  ) => _runPhoto(() async {
    // CameraX cho phép chụp khi đang quét. _isTakingPhoto chặn các khung tiếp.
    if (defaultTargetPlatform != TargetPlatform.android &&
        camera.value.isStreamingImages) {
      await camera.stopImageStream();
    }
    if (!mounted || !identical(camera, _cameraController)) return null;
    final requested = _scanClock.elapsed;
    final photo = camera.takePicture();
    if (kDebugMode) {
      debugPrint(
        'Auto capture: first valid frame to request '
        '${(requested - firstFrame).inMicroseconds / 1000} ms '
        '(target ${LiveTongueGate.captureTarget.inMilliseconds} ms)',
      );
    }
    return photo;
  }, gallery: false);

  Future<void> _pickImageFromGallery() =>
      _runPhoto(widget.pickPhoto, gallery: true);

  Future<void> _runPhoto(
    Future<XFile?> Function() getPhoto, {
    required bool gallery,
  }) async {
    final automatic = !gallery;
    if (_isTakingPhoto || _changingFlash || _stage == CameraStage.analyzing) {
      return;
    }
    final request = ++_photoRequest;
    final originalStage = _stage;
    setState(() {
      _isTakingPhoto = true;
      _photoIssue = null;
      _resetScan();
      if (automatic) _signal = CameraGuideSignal.detected;
      if (gallery) _closeCamera();
    });

    bool isCurrent() => mounted && request == _photoRequest;
    try {
      final photo = await getPhoto();
      if (photo == null) return;
      if (!isCurrent()) {
        await removePickedPhotoCopy(photo);
        return;
      }

      setState(() {
        _stage = CameraStage.analyzing;
        _closeCamera();
      });
      final bytes = await readPickedPhoto(photo);
      if (!isCurrent()) return;
      final outcome = await widget.recognizePhoto(bytes);
      if (!isCurrent()) {
        outcome.capture?.dispose();
        return;
      }
      if (outcome.capture case final capture? when capture.preview != null) {
        if (automatic) {
          final quality = OnnxTonguePostCaptureEvaluator.evaluateAnalysis(
            capture.snapshot.image,
            capture.snapshot.analysis,
            importedPhoto: true,
          );
          if (!quality.isPassed) {
            capture.dispose();
            _showPhotoIssue(
              !quality.isFullCoverage
                  ? 'Chưa thấy trọn lưỡi. Căn lại trong khung để tự chụp.'
                  : !quality.isLightingGood
                  ? 'Ánh sáng chưa đạt. Tránh bóng tối và ánh sáng trực tiếp.'
                  : !quality.isSharp
                  ? 'Ảnh bị mờ. Giữ yên để máy lấy nét và tự chụp lại.'
                  : quality.rejectionReason ?? 'Căn lại lưỡi để tự chụp.',
            );
            return;
          }
          _failedShots = 0;
          // Ảnh tự chụp đủ sáu vùng và rõ hướng có thể bỏ qua bước chỉnh tay.
          if (capture.directionDetected &&
              capture.preview!.regionCenters.length == 6) {
            _photoRequest++; // Navigation owns the image. Do not reopen the camera.
            unawaited(HapticFeedback.lightImpact());
            widget.onProceedToQuiz(capture);
            return;
          }
          _axisIssue =
              'Chưa chắc hướng lưỡi. Kiểm tra cuống ở trên và chóp ở dưới.';
        }
        _showConfirmation(capture);
        return;
      }
      outcome.capture?.dispose();
      if (gallery && bytes.length >= 8) {
        // Giữ ảnh nhập bị xoay để người dùng chỉnh hướng và nhận diện lại.
        ui.Image? decoded;
        try {
          decoded = (await TonguePipelineRepository.decodeImageBytes(bytes)).$1;
        } catch (_) {
          // Ảnh không đọc được sẽ đi theo luồng báo lỗi bên dưới.
        }
        if (!isCurrent()) {
          decoded?.dispose();
          return;
        }
        if (decoded != null) {
          setState(() {
            _unrecognized = decoded;
            _retryDegrees = 0;
            _photoIssue = outcome.message;
            _stage = CameraStage.adjust;
          });
          return;
        }
      }
      _showPhotoIssue(outcome.message ?? 'Hãy chọn ảnh thấy rõ toàn bộ lưỡi.');
    } catch (error) {
      if (isCurrent()) {
        debugPrint('Tongue photo failed: $error');
        _showPhotoIssue(
          _stage == CameraStage.analyzing
              ? 'Không thể đọc ảnh này. Hãy chụp hoặc chọn ảnh khác.'
              : 'Không thể mở camera hoặc thư viện ảnh.',
        );
      }
    } finally {
      if (isCurrent()) {
        setState(() {
          _isTakingPhoto = false;
          if (automatic && _stage != CameraStage.confirmation) {
            _retryAfter = _scanClock.elapsed + const Duration(seconds: 2);
            if (++_failedShots >= 3) {
              _autoCapture = false;
              _photoIssue = 'Tự chụp tạm dừng sau 3 lần thử. Hãy căn lại lưỡi rồi bật lại tự chụp.';
            }
          }
          if (!gallery && _stage != CameraStage.confirmation) _closeCamera();
          if (_stage != CameraStage.confirmation &&
              _stage != CameraStage.adjust) {
            _stage = _stage == CameraStage.analyzing || _photoIssue != null
                ? CameraStage.capture
                : originalStage;
          }
        });
        _openCamera();
      }
    }
  }

  void _showPhotoIssue(String message) => setState(() => _photoIssue = message);

  void _showConfirmation(RecognizedTongueCapture capture) {
    _unrecognized?.dispose();
    setState(() {
      _unrecognized = null;
      _initialAxis = capture.landmarks;
      _orientationChecked = false;
      _pendingCapture = capture;
      _photoIssue = null;
      _stage = CameraStage.confirmation;
    });
  }

  Future<void> _retryRotatedPhoto() async {
    final source = _unrecognized;
    if (source == null || _isTakingPhoto) return;
    final request = ++_photoRequest;
    bool current() =>
        mounted && _photoRequest == request && identical(source, _unrecognized);
    setState(() => _isTakingPhoto = true);
    ui.Image? rotated;
    try {
      rotated = TonguePortrait.rotate(
        source.width,
        source.height,
        _retryDegrees * math.pi / 180,
        portrait: false,
      ).render(source);
      final data = await rotated.toByteData(format: ui.ImageByteFormat.png);
      if (!current()) return;
      if (data == null) throw StateError('Ảnh trống');
      final outcome = await widget.recognizePhoto(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (!current()) {
        outcome.capture?.dispose();
        return;
      }
      if (outcome.capture case final capture? when capture.preview != null) {
        _showConfirmation(capture);
      } else {
        outcome.capture?.dispose();
        _showPhotoIssue(
          outcome.message ?? 'Chưa nhận diện được lưỡi. Hãy chọn ảnh khác.',
        );
      }
    } catch (_) {
      if (current()) {
        _showPhotoIssue(
          'Không thể nhận diện lại ảnh. Hãy thử hướng khác hoặc chọn ảnh mới.',
        );
      }
    } finally {
      rotated?.dispose();
      if (mounted && request == _photoRequest) {
        setState(() => _isTakingPhoto = false);
      }
    }
  }

  Future<void> _rotatePreview(int degrees) async {
    final capture = _pendingCapture;
    if (capture == null || _markingAxis || _aligningAxis) return;
    setState(() {
      _orientationChecked = false;
      _aligningAxis = true;
      _axisIssue = null;
    });
    RecognizedTongueCapture? next;
    try {
      next = degrees == 0
          ? await capture.resetPreview(_initialAxis!)
          : await capture.rotatePreview(degrees);
    } catch (_) {
      // Giữ bản xem trước gần nhất nếu xoay ảnh thất bại.
    }
    if (!mounted || !identical(_pendingCapture, capture)) {
      next?.dispose();
      return;
    }
    setState(() {
      _aligningAxis = false;
      if (next == null) {
        _axisIssue =
            'Chưa thể xoay theo hướng này. Hãy chọn lại cuống và đầu lưỡi.';
      } else {
        _pendingCapture = next;
      }
    });
    if (next != null) capture.dispose();
  }

  void _showCaptureStage() {
    _unrecognized?.dispose();
    _unrecognized = null;
    _initialAxis = null;
    _orientationChecked = false;
    final discarded = _pendingCapture;
    setState(() {
      _pendingCapture = null;
      _resetAxisEdit();
      _photoRequest++;
      _isTakingPhoto = false;
      _photoIssue = null;
      _autoCapture = true;
      _failedShots = 0;
      _resetScan();
      _stage = CameraStage.capture;
    });
    discarded?.dispose();
    _openCamera();
  }

  void _resetAxisEdit() {
    _markingAxis = false;
    _markPosteriorLine = false;
    _secondPosterior = null;
    _aligningAxis = false;
    _markedBase = null;
    _markedBaseOnPhoto = null;
    _axisIssue = null;
  }

  void _toggleAxisEdit({bool posteriorLine = false}) {
    setState(() {
      final start = !_markingAxis;
      _resetAxisEdit();
      _orientationChecked = false;
      _markingAxis = start;
      _markPosteriorLine = start && posteriorLine;
    });
  }

  // Nhận cuống và chóp, hoặc hai đầu rãnh chữ V rồi đến chóp.
  Future<void> _markAxisPoint(NormalizedPoint photoPoint) async {
    final capture = _pendingCapture;
    if (capture == null || !_markingAxis || _aligningAxis) return;
    final sourcePoint = capture.preview?.sourcePoint(photoPoint);
    if (sourcePoint == null || !capture.containsTonguePoint(sourcePoint)) {
      setState(() => _axisIssue = 'Hãy chạm vào phần lưỡi trong ảnh.');
      return;
    }

    final base = _markedBase;
    if (base == null) {
      setState(() {
        _markedBase = sourcePoint;
        _markedBaseOnPhoto = photoPoint;
        _axisIssue = null;
      });
      return;
    }

    if (_markPosteriorLine && _secondPosterior == null) {
      setState(() {
        _secondPosterior = photoPoint;
        _axisIssue = null;
      });
      return;
    }

    setState(() {
      _aligningAxis = true;
      _axisIssue = null;
    });
    RecognizedTongueCapture? adjusted;
    try {
      final second = _secondPosterior;
      adjusted = second == null
          ? await capture.withLandmarks(
              TongueLandmarks(base: base, tip: sourcePoint, confirmed: false),
            )
          : await capture.withPosteriorLine(
              base,
              capture.preview!.sourcePoint(second),
              sourcePoint,
            );
    } catch (_) {
      // Cho phép chỉnh lại nếu không dựng được ảnh xem trước.
      if (mounted && identical(_pendingCapture, capture)) {
        setState(() {
          _aligningAxis = false;
          _axisIssue = 'Chưa thể cập nhật mốc. Vui lòng thử lại.';
        });
      }
      return;
    }
    if (!mounted || !identical(_pendingCapture, capture)) {
      adjusted?.dispose();
      return;
    }
    if (adjusted == null) {
      setState(() {
        _aligningAxis = false;
        _markedBase = null;
        _markedBaseOnPhoto = null;
        _secondPosterior = null;
        _axisIssue = _markPosteriorLine
            ? 'Chọn lại hai đầu rãnh chữ V ở phía sau và chóp lưỡi ở phía trước.'
            : 'Chọn lại điểm giữa viền sau và chóp lưỡi dọc rãnh giữa.';
      });
      return;
    }
    setState(() {
      _pendingCapture = adjusted;
      _resetAxisEdit();
    });
    capture.dispose();
  }

  void _confirmPhoto() {
    final capture = _pendingCapture;
    if (capture == null ||
        _markingAxis ||
        _aligningAxis ||
        !_orientationChecked) {
      return;
    }
    setState(() {
      _pendingCapture = null;
      _stage = CameraStage.capture;
    });
    widget.onProceedToQuiz(capture);
  }

  void _goBack() {
    if (_stage == CameraStage.capture) {
      widget.onBackToHome();
    } else {
      _showCaptureStage();
    }
  }

  Future<void> _showQuickGuideDialog() async {
    setState(() {
      _guideOpen = true;
      _resetScan();
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          context.tr('Cách chụp ảnh lưỡi rõ'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              _DialogStepRow(
                imagePath: 'assets/images/guide_step1_pose.jpg',
                title: '1. Tư thế chuẩn',
                description: 'Há miệng vừa phải, đưa lưỡi ra tự nhiên về phía trước, thả lỏng cơ hàm.',
              ),
              SizedBox(height: 12),
              _DialogStepRow(
                imagePath: 'assets/images/guide_step2_tongue.jpg',
                title: '2. Đặt lưỡi vào giữa khung',
                description: 'Giữ máy cách khoảng 25–30 cm và để toàn bộ lưỡi nằm trong khung nét đứt.',
              ),
              SizedBox(height: 12),
              _DialogStepRow(
                imagePath: 'assets/images/guide_step3_light.jpg',
                title: '3. Nguồn sáng rõ ràng',
                description:
                    'Quay mặt về phía ánh sáng để vùng gốc lưỡi không bị tối.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              context.tr('Đã hiểu'),
              style: TextStyle(
                color: BreathCareColors.primaryDark,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _guideOpen = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _goBack();
    },
    child: ScreenEntrance(
      key: ValueKey(_stage),
      child: switch (_stage) {
        CameraStage.capture => _buildCaptureStage(),
        CameraStage.guide => _buildDetailsStage(
          title: 'Hướng dẫn chụp ảnh',
          onBack: _showCaptureStage,
          content: _buildGuideStage(),
        ),
        CameraStage.analyzing => _buildDetailsStage(
          title: 'Nhận diện lưỡi',
          onBack: _showCaptureStage,
          content: Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                CircularProgressIndicator(color: BreathCareColors.primary),
                SizedBox(height: 16),
                Text(context.tr('Đang căn thẳng lưỡi và kiểm tra ảnh…')),
              ],
            ),
          ),
        ),
        CameraStage.adjust => _buildRetryEditor(),
        CameraStage.confirmation => _buildPhotoConfirmation(_pendingCapture!),
      },
    ),
  );

  Widget _rotationTools({bool retry = false}) {
    final busy = _aligningAxis || _isTakingPhoto;
    return Material(
      color: BreathCareColors.surfaceVariant,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          for (final (angle, icon, label, hint) in const [
            (-90, Icons.rotate_left, '90°', 'Xoay trái 90°'),
            (90, Icons.rotate_right, '90°', 'Xoay phải 90°'),
            (180, Icons.sync, '180°', 'Xoay 180°'),
            (-1, Icons.rotate_left, '1°', 'Chỉnh trái 1°'),
            (1, Icons.rotate_right, '1°', 'Chỉnh phải 1°'),
            (0, Icons.restore, 'Đặt lại', 'Khôi phục ảnh ban đầu'),
          ])
            Expanded(
              child: Tooltip(
                message: context.tr(hint),
                child: InkWell(
                  key: ValueKey('turn-$angle'),
                  onTap: busy
                      ? null
                      : () {
                          if (retry) {
                            setState(
                              () => _retryDegrees = angle == 0
                                  ? 0
                                  : (_retryDegrees + angle) % 360,
                            );
                          } else {
                            unawaited(_rotatePreview(angle));
                          }
                        },
                  child: Container(
                    height: 54,
                    decoration: BoxDecoration(
                      border: angle == -1 || angle == 0
                          ? const Border(
                              left: BorderSide(
                                color: BreathCareColors.borderStrong,
                              ),
                            )
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icon,
                          size: 22,
                          color: busy ? Colors.grey : BreathCareColors.primary,
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              context.tr(label),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _editorLayout({
    required Widget photo,
    required List<Widget> controls,
    required Widget action,
    required bool retry,
  }) {
    final tools = Material(
      color: BreathCareColors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...controls,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _showCaptureStage,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(context.tr('Chụp lại')),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: action),
              ],
            ),
          ],
        ),
      ),
    );
    final preview = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: photo,
    );
    return Material(
      color: BreathCareColors.background,
      child: Column(
        children: [
          _CameraTopBar(
            title: 'Xác nhận ảnh',
            caption: retry ? 'Chỉnh hướng ảnh' : 'Đã nhận diện vùng lưỡi',
            onBack: _showCaptureStage,
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, size) {
                  // Giữ ảnh trong tầm nhìn khi màn hình thấp hoặc nằm ngang.
                  if (size.maxWidth >= 530 && size.maxHeight < 440) {
                    return Row(
                      children: [
                        Expanded(child: preview),
                        SizedBox(
                          width: size.maxWidth.clamp(600, 840) * .5,
                          child: SingleChildScrollView(child: tools),
                        ),
                      ],
                    );
                  }
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: BreathCareColors.maxContentWidth,
                      ),
                      child: Column(
                        children: [
                          Expanded(child: preview),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: size.maxHeight * .65,
                            ),
                            child: SingleChildScrollView(child: tools),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRetryEditor() {
    final source = _unrecognized!;
    final transform = TonguePortrait.rotate(
      source.width,
      source.height,
      _retryDegrees * math.pi / 180,
      portrait: false,
    );
    return _editorLayout(
      retry: true,
      photo: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: BreathCareColors.textPrimary,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: transform.width.toDouble(),
              height: transform.height.toDouble(),
              child: OverflowBox(
                minWidth: source.width.toDouble(),
                maxWidth: source.width.toDouble(),
                minHeight: source.height.toDouble(),
                maxHeight: source.height.toDouble(),
                child: Transform.rotate(
                  angle: transform.angle,
                  child: RawImage(image: source),
                ),
              ),
            ),
          ),
        ),
      ),
      controls: [
        Text(
          context.tr(_photoIssue ?? 'Chưa nhận diện được vùng lưỡi.'),
          textAlign: TextAlign.center,
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            context.tr('Xoay ảnh để cuống lưỡi ở trên, đầu lưỡi ở dưới.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13),
          ),
        ),
        _rotationTools(retry: true),
        if (_isTakingPhoto) const LinearProgressIndicator(),
      ],
      action: FilledButton(
        onPressed: _isTakingPhoto ? null : _retryRotatedPhoto,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            context.tr(_isTakingPhoto ? 'Đang xử lý…' : 'Nhận diện lại'),
          ),
        ),
      ),
    );
  }

  Widget _landmarkTools() {
    if (!_markingAxis) {
      return Row(
        children: [
          for (final (line, label, icon) in const [
            (false, '2 mốc · Cuống, chóp', Icons.straighten),
            (true, '3 mốc · Rãnh V', Icons.grid_on_outlined),
          ])
            Expanded(
              child: TextButton(
                key: ValueKey(line ? 'axis-3' : 'axis-2'),
                onPressed: _aligningAxis
                    ? null
                    : () => _toggleAxisEdit(posteriorLine: line),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      Icon(icon, size: 17),
                      const SizedBox(width: 4),
                      Text(
                        context.tr(label),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    final step = _markedBase == null
        ? 1
        : _secondPosterior == null
        ? 2
        : 3;
    final instruction = _markedBase == null
        ? (_markPosteriorLine
              ? 'Chạm một đầu rãnh chữ V phía sau các nhú đài.'
              : 'Chạm vào giữa viền sau cùng của mặt lưng lưỡi nhìn thấy rõ.')
        : _markPosteriorLine && _secondPosterior == null
        ? 'Chạm đầu còn lại của rãnh chữ V.'
        : 'Chạm điểm tận cùng của chóp lưỡi.';
    return Column(
      children: [
        Row(
          children: [
            Text(
              '$step/${_markPosteriorLine ? 3 : 2}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: BreathCareColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  context.tr(instruction),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: _aligningAxis || _markedBase == null
                    ? null
                    : () => setState(() {
                        if (_secondPosterior != null) {
                          _secondPosterior = null;
                        } else {
                          _markedBase = null;
                          _markedBaseOnPhoto = null;
                        }
                        _axisIssue = null;
                      }),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(context.tr('Lùi một mốc')),
                ),
              ),
            ),
            Expanded(
              child: TextButton(
                onPressed: _aligningAxis ? null : _toggleAxisEdit,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(context.tr('Hủy chọn điểm')),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPhotoConfirmation(RecognizedTongueCapture capture) {
    final preview = capture.preview!;
    return _editorLayout(
      retry: false,
      photo: TongueAnalyzedCanvasOverlay(
        image: preview.image,
        zoomToTongue: true,
        fitEditor: true,
        enableLayerSettings: !_markingAxis && !_aligningAxis,
        modelOutput: TongueSegmentationModelOutput(
          contourPoints: preview.contourPoints,
          gridFrame: _markingAxis ? const [] : preview.gridFrame,
          dividerPolylines: _markingAxis ? const [] : preview.dividers,
          regionCentroids: _markingAxis ? const {} : preview.regionCenters,
        ),
        showCoverage: false,
        showBoundingBox: !_markingAxis,
        posteriorEnd: _secondPosterior,
        axisBase: _markingAxis ? _markedBaseOnPhoto : preview.base,
        axisTip: _markingAxis ? null : preview.tip,
        onPhotoTap: _markingAxis && !_aligningAxis ? _markAxisPoint : null,
      ),
      controls: [
        if (_aligningAxis) const LinearProgressIndicator(),
        if (_axisIssue != null)
          Text(
            context.tr(_axisIssue!),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (!_markingAxis) _rotationTools(),
        if (preview.base != null) _landmarkTools(),
        if (!_markingAxis)
          CheckboxListTile(
            key: const ValueKey('confirm-tongue-direction'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                context.tr('Cuống ở trên · Chóp ở dưới'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            ),
            value: _orientationChecked,
            onChanged: _aligningAxis
                ? null
                : (value) =>
                      setState(() => _orientationChecked = value == true),
          ),
      ],
      action: FilledButton(
        onPressed: _markingAxis || _aligningAxis || !_orientationChecked
            ? null
            : _confirmPhoto,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(context.tr('Tiếp tục')),
        ),
      ),
    );
  }

  Widget _buildDetailsStage({
    required String title,
    required VoidCallback onBack,
    required Widget content,
  }) => Container(
    color: BreathCareColors.background,
    child: Column(
      children: [
        _CameraTopBar(title: title, onBack: onBack),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: BreathCareColors.maxContentWidth,
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: content,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildCaptureStage() {
    return Container(
      color: BreathCareColors.background,
      child: SafeArea(
        child: Column(
          children: [
            // 1. Top bar [X] và [?]
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    onTap: widget.onBackToHome,
                    borderRadius: BorderRadius.circular(21),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: BreathCareColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: BreathCareColors.borderStrong,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_back,
                        color: BreathCareColors.primaryDark,
                        size: 18,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      context.tr('Chụp ảnh lưỡi'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: BreathCareColors.primaryDark,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: _isTakingPhoto
                        ? null
                        : () => setState(() {
                            _stage = CameraStage.guide;
                            _closeCamera();
                          }),
                    borderRadius: BorderRadius.circular(21),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: BreathCareColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: BreathCareColors.borderStrong,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '?',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Hướng dẫn gọn để dành chiều cao cho hình camera.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton.icon(
                onPressed: _showQuickGuideDialog,
                icon: const Icon(Icons.info_outline, size: 18),
                label: Text(context.tr('Mẹo chụp ảnh rõ')),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
              ),
            ),

            // 3. Khung ngắm trọng tâm lưỡi chuẩn giải phẫu
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  key: const ValueKey('capture-camera-preview'),
                  width: double.infinity,
                  color: BreathCareColors.background,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_cameraController != null)
                        SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width:
                                  _cameraController!
                                      .value
                                      .previewSize
                                      ?.height ??
                                  1,
                              height:
                                  _cameraController!.value.previewSize?.width ??
                                  1,
                              child: CameraPreview(_cameraController!),
                            ),
                          ),
                        )
                      else
                        Container(
                          color: BreathCareColors.surfaceVariant,
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.videocam_outlined,
                                    size: 40,
                                    color: BreathCareColors.primaryDark
                                        .withValues(alpha: 0.65),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    context.tr(
                                      _cameraOpening && !_cameraUnavailable
                                          ? 'Đang kết nối camera…'
                                          : 'Bạn có thể chọn ảnh từ thư viện.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: BreathCareColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (_cameraController != null)
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              _viewport = constraints.biggest;
                              return IgnorePointer(
                                child: CustomPaint(
                                  painter: _LiveTongueGuidePainter(
                                    box: _autoCapture ? _liveBox : null,
                                    color: _statusColor,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      if (_cameraController != null || _cameraUnavailable)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: _buildCameraOptions(),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 4. Thẻ trạng thái hướng dẫn
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF16232E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _statusColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _photoIssue != null
                              ? Icons.error_outline
                              : switch (_signal) {
                                  CameraGuideSignal.ready =>
                                    Icons.center_focus_strong,
                                  CameraGuideSignal.detected =>
                                    Icons.check_circle,
                                  CameraGuideSignal.unclear =>
                                    Icons.info_outline,
                                  CameraGuideSignal.missing =>
                                    Icons.error_outline,
                                },
                          color: _statusColor,
                          size: 21,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              context.tr(_captureMessage),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _statusColor,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_isTakingPhoto)
                      const LinearProgressIndicator()
                    else if (_liveStatus == LiveTongueStatus.steady) ...[
                      const SizedBox(height: 5),
                      LinearProgressIndicator(
                        value: _scanGate.progress,
                        color: _statusColor,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // 5. Chọn ảnh hoặc đổi camera. Việc chụp do bộ quét tự kích hoạt.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _CaptureSideAction(
                      icon: Icons.photo_library_outlined,
                      label: 'Tải ảnh lên',
                      onTap: _pickImageFromGallery,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CaptureSideAction(
                      icon: Icons.flip_camera_ios,
                      label: _isFrontCamera ? 'Camera trước' : 'Camera sau',
                      onTap: _switchCamera,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraOptions() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_liveUnavailable || _cameraUnavailable)
        IconButton.filledTonal(
          tooltip: context.tr('Thử lại'),
          onPressed: _cameraOpening || _isTakingPhoto || _changingFlash
              ? null
              : () {
                  setState(() {
                    _closeCamera();
                    _cameraUnavailable = false;
                    _liveUnavailable = false;
                    _autoCapture = true;
                    _failedShots = 0;
                    _retryAfter = Duration.zero;
                    _photoIssue = null;
                  });
                  _openCamera();
                },
          icon: const Icon(Icons.refresh),
        )
      else
        IconButton.filledTonal(
          tooltip: context.tr(_autoCapture ? 'Tắt tự chụp' : 'Bật tự chụp'),
          isSelected: _autoCapture,
          onPressed: _isTakingPhoto
              ? null
              : () => setState(() {
                  _autoCapture = !_autoCapture;
                  _failedShots = 0;
                  _retryAfter = Duration.zero;
                  _photoIssue = null;
                  _resetScan();
                }),
          icon: Icon(
            _autoCapture ? Icons.center_focus_strong : Icons.center_focus_weak,
          ),
        ),
      if (_cameraController != null) ...[
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: context.tr(
            _hasFlash
                ? (_flashOn ? 'Tắt flash' : 'Bật flash')
                : 'Camera này không có flash',
          ),
          onPressed: !_hasFlash || _changingFlash || _isTakingPhoto
              ? null
              : _toggleFlash,
          icon: Icon(_flashOn ? Icons.flash_on : Icons.flash_off),
        ),
      ],
    ],
  );

  Widget _buildGuideStage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Banner minh họa tiêu chuẩn lâm sàng
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: BreathCareColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: BreathCareColors.border),
          ),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: 2.2,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/guide_tongue_focus.png',
                        fit: BoxFit.cover,
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.70),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            context.tr('TRƯỚC KHI CHỤP'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('Chụp ảnh bề mặt lưỡi'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: BreathCareColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                context.tr(
                  'Chụp rõ toàn bộ lưỡi, từ gốc đến đầu, dưới ánh sáng đều.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: BreathCareColors.textSecondary,
                  height: 1.32,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3 quy tắc chụp ảnh đạt chuẩn
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: BreathCareColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: BreathCareColors.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.tr('3 mẹo chụp ảnh rõ'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: BreathCareColors.primaryTint,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      context.tr('ẢNH THỰC TẾ'),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const _GuidePhotoCard(
                imagePath: 'assets/images/guide_posture_standard.png',
                stepNumber: '1',
                title: 'Há to miệng và đưa lưỡi ra',
                description: 'Thả lỏng hàm và đưa lưỡi ra vừa đủ để thấy toàn bộ bề mặt.',
              ),
              const SizedBox(height: 8),
              const _GuidePhotoCard(
                imagePath: 'assets/images/guide_tongue_focus.png',
                stepNumber: '2',
                title: 'Căn lưỡi ở chính giữa khung',
                description:
                    'Để đầu lưỡi và hai bên lưỡi nằm trọn trong khung.',
              ),
              const SizedBox(height: 8),
              const _GuidePhotoCard(
                imagePath: 'assets/images/guide_lighting_environment.png',
                stepNumber: '3',
                title: 'Chọn nơi sáng đều',
                description: 'Quay về phía ánh sáng. Tránh để gốc lưỡi bị tối hoặc ảnh bị lóa.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        Material(
          color: BreathCareColors.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: Icon(Icons.grid_on_outlined),
            title: Text(context.tr('Từ ảnh chụp đến kết quả')),
            subtitle: Text(
              context.tr('Cách kiểm tra lưới và cách ứng dụng phân tích ảnh'),
            ),
            childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CaptureStep(
                title: '1. Chụp hoặc tải ảnh lên',
                text: 'Giữ máy ổn định để ứng dụng tự chụp khi thấy rõ toàn bộ lưỡi. Nếu đường viền bỏ sót một phần lưỡi, hãy chụp lại.',
              ),
              _CaptureStep(
                title: '2. Kiểm tra sáu vùng',
                text: 'Ảnh tự chụp đủ rõ sẽ được căn thẳng và chuyển tiếp. Nếu máy chưa xác định được hướng, hãy kiểm tra trục dọc theo rãnh giữa. Nếu thấy rõ rãnh chữ V, chạm lần lượt hai đầu rãnh rồi chạm chóp lưỡi. Nếu không, dùng giữa viền sau nhìn thấy và chóp lưỡi. A, B, C ở nửa sau và D, E, F ở nửa trước.',
              ),
              _CaptureStep(
                title: '3. Xác nhận đúng người',
                text: 'Xác nhận người trong ảnh rồi mở bảng hỏi. Trong lúc bạn trả lời, ứng dụng kiểm tra độ nét, ánh sáng và ước tính phần rêu trong từng vùng.',
              ),
              _CaptureStep(
                title: '4. Xem kết quả',
                text: 'Hoàn tất bảng hỏi và mở mục Phân tích. Tỷ lệ phần trăm cho biết diện tích nghi có rêu trong mỗi vùng. Bạn có thể xem lại ảnh và kết quả trong Lịch sử.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Material(
          color: BreathCareColors.primary,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: _showCaptureStage,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      context.tr('Mở camera'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: BreathCareColors.surface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: _pickImageFromGallery,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: BreathCareColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.file_upload,
                    color: BreathCareColors.primary,
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.tr('Chọn ảnh có sẵn'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: BreathCareColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CameraTopBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  final String caption;
  const _CameraTopBar({
    required this.title,
    required this.onBack,
    this.caption = 'BREATHCARE',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: BreathCareColors.surface,
        border: Border(bottom: BorderSide(color: BreathCareColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: BreathCareColors.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  InkWell(
                    onTap: onBack,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 38,
                        minHeight: 38,
                      ),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: BreathCareColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: BreathCareColors.border),
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: BreathCareColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.tr(caption),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: BreathCareColors.primary,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.tr(title),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: BreathCareColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptureSideAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CaptureSideAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: BreathCareColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: BreathCareColors.borderStrong),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: BreathCareColors.primaryDark, size: 20),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(label),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                color: BreathCareColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CaptureStep extends StatelessWidget {
  const _CaptureStep({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(title),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: BreathCareColors.primaryDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(context.tr(text), style: const TextStyle(height: 1.4)),
      ],
    ),
  );
}

class _GuidePhotoCard extends StatelessWidget {
  final String imagePath;
  final String stepNumber;
  final String title;
  final String description;

  const _GuidePhotoCard({
    required this.imagePath,
    required this.stepNumber,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: BreathCareColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              imagePath,
              width: 68,
              height: 60,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: const BoxDecoration(
                        color: BreathCareColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        context.tr(stepNumber),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        context.tr(title),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr(description),
                  style: const TextStyle(
                    fontSize: 11,
                    color: BreathCareColors.textSecondary,
                    height: 1.32,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DialogStepRow extends StatelessWidget {
  final String imagePath;
  final String title;
  final String description;

  const _DialogStepRow({
    required this.imagePath,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.asset(
            imagePath,
            width: 52,
            height: 52,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(title),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: BreathCareColors.textPrimary,
                ),
              ),
              Text(
                context.tr(description),
                style: const TextStyle(
                  fontSize: 11,
                  color: BreathCareColors.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveTongueGuidePainter extends CustomPainter {
  const _LiveTongueGuidePainter({required this.box, required this.color});

  final Rect? box;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = liveTongueGuide(size);
    final window = RRect.fromRectAndRadius(guide, const Radius.circular(18));
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(window);
    canvas.drawPath(shade, Paint()..color = const Color(0x55000000));
    canvas.drawRRect(
      window,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final tongue = box;
    if (tongue == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(tongue, const Radius.circular(5)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _LiveTongueGuidePainter oldDelegate) =>
      box != oldDelegate.box || color != oldDelegate.color;
}
