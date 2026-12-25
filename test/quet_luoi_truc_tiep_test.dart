import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/quet_luoi_truc_tiep.dart';
import 'package:mobileapp/engine/vision/bo_chuyen_doi_mo_hinh_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/engine/vision/tien_xu_ly_anh_thi_giac.dart';
import 'package:mobileapp/ui/man_hinh_chup_anh.dart';

void main() {
  test('Only the newest pending frame is consumed, with its original time', () {
    final frames = LatestScanFrame<int>();
    frames.offer(1, Duration.zero);
    frames.offer(2, const Duration(milliseconds: 33));
    const now = Duration(milliseconds: 70);
    final next = frames.take(now);
    expect(next?.frame, 2);
    expect(next?.received, const Duration(milliseconds: 33));
    expect(frames.take(now), isNull);
    frames.offer(3, now);
    expect(frames.take(now + LiveTongueGate.captureTarget)?.frame, 3);
    frames.offer(4, now);
    expect(frames.take(now + const Duration(milliseconds: 51)), isNull);
    frames.offer(5, now);
    frames.clear();
    expect(frames.take(now), isNull);
  });

  test('Camera resize preserves area weights, padding and channel order', () {
    final pixels = Int32List(288 * 384);
    pixels[0] = 0xff900000;
    pixels[1] = 0xff009000;
    pixels[288 + 1] = 0xff000090;
    pixels.last = 0xff909090;
    final image = RgbImage(width: 288, height: 384, pixels: pixels);
    const plane = 320 * 320;
    final chw = VisionPreprocessing.letterbox(
      image,
      320,
      imagenet: false,
      padding: 114,
    ).values;
    expect(chw[39], closeTo(114 / 255, 1e-7));
    expect(chw[40], closeTo(100 / 255, 1e-7));
    expect(chw[plane + 40], closeTo(20 / 255, 1e-7));
    expect(chw[2 * plane + 40], closeTo(4 / 255, 1e-7));
    expect(chw[plane - 41], closeTo(100 / 255, 1e-7));
    final hwc = VisionPreprocessing.letterbox(
      image,
      320,
      imagenet: true,
      channelsLast: true,
    ).values;
    expect(hwc[120], closeTo((100 / 255 - .485) / .229, 1e-6));
    expect(hwc[121], closeTo((20 / 255 - .456) / .224, 1e-6));
    expect(hwc[122], closeTo((4 / 255 - .406) / .225, 1e-6));
  });

  group('Live tracking', () {
    const guide = Rect.fromLTWH(0, 0, 200, 250);
    const tongue = Rect.fromLTWH(50, 45, 100, 160);
    late LiveTongueGate gate;
    setUp(() => gate = LiveTongueGate());
    LiveTongueStatus scan(int ms, {double score = .92, Rect box = tongue}) =>
        gate.check(box, guide, score, Duration(milliseconds: ms));

    void slowScans(int count) {
      for (var i = 0; i < count; i++) {
        gate.recordDetectionTime(const Duration(milliseconds: 200));
      }
    }

    test('Only sustained delays switch the current camera to 320 px', () {
      gate.recordDetectionTime(const Duration(seconds: 1));
      gate.recordDetectionTime(const Duration(milliseconds: 50));
      slowScans(2);
      expect(gate.mode.maxSide, 384);
      expect(gate.fitsGuide(tongue, guide, .79), isFalse);
      slowScans(1);
      expect(gate.mode.maxSide, 320);
      gate.reset();
      gate.recordDetectionTime(const Duration(milliseconds: 80));
      expect(gate.mode, LiveScanMode.lightweight);
      expect(LiveTongueGate().mode, LiveScanMode.standard);
    });

    test('Lightweight scans need two stable samples and a surface', () {
      slowScans(3);
      expect(gate.fitsGuide(tongue, guide, .70), isTrue);
      expect(scan(0, score: .70), LiveTongueStatus.steady);
      expect(scan(33, score: .70), LiveTongueStatus.capture);
      expect(gate.confirmSurface(tongue, guide, .70), LiveTongueStatus.capture);
      expect(gate.confirmSurface(null, guide, .70), LiveTongueStatus.searching);
      expect(gate.progress, 0);
      const clipped = Rect.fromLTWH(3, 45, 150, 160);
      expect(gate.confirmSurface(clipped, guide, .73), LiveTongueStatus.align);
    });

    test('Only the next matching frame within 50 ms can reuse YOLO', () {
      const image = Size(240, 320);
      const viewport = Size(300, 600);
      const detection = Detection(
        box: PixelBox(left: 50, top: 45, right: 150, bottom: 205),
        confidence: .95,
      );
      void prepare() {
        gate.reset();
        expect(scan(100), LiveTongueStatus.steady);
        gate.rememberDetection(detection, image, viewport);
      }

      const deadline = Duration(milliseconds: 150);
      prepare();
      expect(gate.takeReference(deadline, image, viewport), same(detection));
      expect(gate.takeReference(deadline, image, viewport), isNull);
      expect(gate.matchesAnchor(tongue), isTrue);
      expect(gate.matchesAnchor(tongue.shift(const Offset(20, 0))), isFalse);
      for (final ms in [100, 151]) {
        prepare();
        expect(
          gate.takeReference(Duration(milliseconds: ms), image, viewport),
          isNull,
        );
      }
      prepare();
      expect(
        gate.takeReference(deadline, const Size(288, 384), viewport),
        isNull,
      );
      prepare();
      expect(gate.takeReference(deadline, image, const Size(320, 640)), isNull);
      prepare();
      gate.reset();
      expect(gate.takeReference(deadline, image, viewport), isNull);
    });

    test('A weak frame cannot start or finish a lightweight scan', () {
      slowScans(3);
      expect(scan(0, score: .69), LiveTongueStatus.searching);
      expect(scan(200, score: .75), LiveTongueStatus.steady);
      final before = gate.progress;
      expect(scan(220, score: .69), LiveTongueStatus.searching);
      expect(gate.recovering, isTrue);
      expect(gate.progress, before);
      expect(scan(240, score: .75), LiveTongueStatus.capture);
      expect(
        gate.confirmSurface(tongue, guide, .69),
        LiveTongueStatus.searching,
      );
    });

    test('A slight offset is allowed only with a complete safe border', () {
      final offset = tongue.shift(const Offset(28, 32));
      expect(gate.fitsGuide(offset, guide, .9), isTrue);
      expect(gate.confirmSurface(offset, guide, .9), LiveTongueStatus.capture);
      expect(
        gate.fitsGuide(tongue.shift(const Offset(31, 0)), guide, .9),
        isFalse,
      );
      const clipped = Rect.fromLTWH(3, 45, 150, 160);
      expect(gate.fitsGuide(clipped, guide, .9), isFalse);
      expect(gate.confirmSurface(clipped, guide, .9), LiveTongueStatus.align);
    });

    test(
      'One weak match keeps progress but never counts as a valid sample',
      () {
        scan(0);
        final before = gate.progress;
        expect(scan(16, score: .72), LiveTongueStatus.searching);
        expect(gate.recovering, isTrue);
        expect(gate.progress, before);
        expect(scan(33), LiveTongueStatus.capture);
        expect(
          gate.confirmSurface(tongue, guide, .79),
          LiveTongueStatus.searching,
        );
      },
    );

    test('Weak matches cannot start, finish or repeatedly extend a hold', () {
      expect(scan(0, score: .74), LiveTongueStatus.searching);
      expect(gate.recovering, isFalse);
      scan(100);
      expect(scan(125, score: .79), LiveTongueStatus.searching);
      expect(scan(150, score: .79), LiveTongueStatus.searching);
      expect(gate.progress, 0);
      expect(scan(840), LiveTongueStatus.steady);
    });

    test('A lost, shifted or stale candidate discards previous samples', () {
      for (final (score, box) in [
        (.64, tongue),
        (.72, tongue.shift(const Offset(24, 0))),
        (.75, tongue.shift(const Offset(0, 41))),
      ]) {
        gate.reset();
        scan(0);
        scan(33, score: score, box: box);
        expect(gate.progress, 0);
      }
      scan(600);
      scan(640, score: .72);
      expect(scan(1421), LiveTongueStatus.steady);
      expect(gate.firstFrame, const Duration(milliseconds: 1421));
      expect(gate.progress, .5);
    });

    test('Movement does not count as the first sharp sample', () {
      scan(0);
      expect(
        scan(170, box: tongue.shift(const Offset(20, 0))),
        LiveTongueStatus.moving,
      );
      expect(scan(200), LiveTongueStatus.steady);
      expect(scan(233), LiveTongueStatus.capture);
    });
  });

  test(
    'Camera starts white and only turns red after an unsuccessful search',
    () {
      CameraGuideSignal search(
        int ms, {
        bool initial = true,
        bool candidate = false,
      }) => CameraGuideSignal.fromScan(
        LiveTongueStatus.searching,
        hasCandidate: candidate,
        elapsed: Duration(milliseconds: ms),
        initial: initial,
      );
      expect(search(0).color, const Color(0xFFFFFFFF));
      expect(search(1999), CameraGuideSignal.ready);
      expect(search(2000).color, const Color(0xFFFF7373));
      expect(search(500, initial: false), CameraGuideSignal.missing);
      expect(search(220, candidate: true), CameraGuideSignal.unclear);
      expect(search(2500, candidate: true), CameraGuideSignal.unclear);
    },
  );

  test(
    'Only steady and capture show green, all correction hints show yellow',
    () {
      for (final status in LiveTongueStatus.values) {
        if (status == LiveTongueStatus.searching) continue;
        final signal = CameraGuideSignal.fromScan(
          status,
          hasCandidate: true,
          elapsed: Duration.zero,
          initial: true,
        );
        final clear =
            status == LiveTongueStatus.steady ||
            status == LiveTongueStatus.capture;
        expect(
          signal.color,
          Color(clear ? 0xFF4ADE80 : 0xFFFFD740),
          reason: status.name,
        );
      }
    },
  );

  test('Auto capture rejects short or clipped tongues before a fast pair', () {
    final gate = LiveTongueGate();
    const guide = Rect.fromLTWH(60, 90, 180, 240);
    const centered = Rect.fromLTWH(100, 134, 100, 152);
    LiveTongueStatus check(Rect? box, int ms, {double confidence = .9}) =>
        gate.check(box, guide, confidence, Duration(milliseconds: ms));

    expect(check(centered, 0, confidence: .2), LiveTongueStatus.searching);
    expect(
      check(const Rect.fromLTWH(100, 139, 100, 110), 100),
      LiveTongueStatus.closer,
    );
    expect(
      check(centered.shift(const Offset(0, 60)), 200),
      LiveTongueStatus.align,
    );
    expect(check(centered, 300), LiveTongueStatus.steady);
    expect(gate.progress, .5);
    expect(check(centered, 333), LiveTongueStatus.capture);
    expect(gate.progress, 1);
    expect(check(null, 1180), LiveTongueStatus.searching);
    expect(check(centered, 1210), LiveTongueStatus.steady);
    expect(
      check(centered.shift(const Offset(16, 0)), 1440),
      LiveTongueStatus.moving,
    );
    expect(check(centered, 2400), LiveTongueStatus.steady);
  });

  test('The 50 ms target never delays an earlier stable frame', () {
    final gate = LiveTongueGate();
    const guide = Rect.fromLTWH(60, 90, 180, 240);
    const box = Rect.fromLTWH(100, 134, 100, 152);
    LiveTongueStatus check(int ms) =>
        gate.check(box, guide, .92, Duration(milliseconds: ms));
    expect(LiveTongueGate.captureTarget, const Duration(milliseconds: 50));
    for (final gap in [16, 33, 50, 67, 200]) {
      gate.reset();
      expect(check(0), LiveTongueStatus.steady);
      expect(check(0), LiveTongueStatus.steady);
      expect(check(gap), LiveTongueStatus.capture);
      expect(gate.firstFrame, Duration.zero);
      expect(gate.confirmSurface(box, guide, .92), LiveTongueStatus.capture);
    }
    gate.reset();
    expect(check(0), LiveTongueStatus.steady);
    expect(check(951), LiveTongueStatus.steady);
    expect(gate.firstFrame, const Duration(milliseconds: 951));
  });

  test(
    'Quality warnings distinguish dim, bright, glare and out of focus frames',
    () {
      const box = PixelBox(left: 0, top: 0, right: 96, bottom: 96);
      LiveTongueStatus? issue(int color) => livePhotoIssue(
        RgbImage(
          width: 96,
          height: 96,
          pixels: Int32List(96 * 96)..fillRange(0, 96 * 96, color),
        ),
        box,
      );
      expect(issue(0xff080808), LiveTongueStatus.dark);
      expect(issue(0xffffffff), LiveTongueStatus.bright);
      expect(issue(0xfff5dede), LiveTongueStatus.glare);
      expect(issue(0xffac6868), LiveTongueStatus.blurry);
    },
  );

  test('Live box mirrors and fits the preview using its center crop', () {
    const detection = Detection(
      box: PixelBox(left: 70, top: 120, right: 130, bottom: 240),
      confidence: .9,
    );
    const image = Size(240, 320);
    const viewport = Size(300, 600);
    final normal = liveTongueBox(detection, image, viewport, mirror: false);
    final mirrored = liveTongueBox(detection, image, viewport, mirror: true);
    expect(normal, const Rect.fromLTRB(56.25, 225, 168.75, 450));
    expect(mirrored.left, viewport.width - normal.right);
    expect(mirrored.right, viewport.width - normal.left);
    expect(mirrored.top, normal.top);
  });

  test('A stable detector box needs a complete segmented surface', () {
    final gate = LiveTongueGate();
    const guide = Rect.fromLTWH(60, 90, 180, 240);
    const detectorBox = Rect.fromLTWH(100, 134, 100, 152);
    const shortSurface = Rect.fromLTWH(106, 150, 84, 102);
    const clippedSurface = Rect.fromLTWH(106, 150, 84, 181);

    expect(
      gate.check(detectorBox, guide, .92, Duration.zero),
      LiveTongueStatus.steady,
    );
    expect(
      gate.check(detectorBox, guide, .92, const Duration(milliseconds: 33)),
      LiveTongueStatus.capture,
    );
    expect(
      gate.confirmSurface(shortSurface, guide, .92),
      LiveTongueStatus.closer,
    );
    expect(
      gate.check(detectorBox, guide, .92, const Duration(milliseconds: 1050)),
      LiveTongueStatus.steady,
    );
    expect(
      gate.confirmSurface(clippedSurface, guide, .92),
      LiveTongueStatus.align,
    );
    expect(gate.confirmSurface(null, guide, .92), LiveTongueStatus.searching);
    expect(
      gate.confirmSurface(detectorBox, guide, .92),
      LiveTongueStatus.capture,
    );
  });

  test('Live detection prefers a valid tongue inside the guide', () async {
    final detector = Yolo11nTongueDetector(
      runner: _TwoTongueRunner(),
      size: 32,
    );
    final frame = RgbImage(width: 32, height: 32, pixels: Int32List(32 * 32));
    final gate = LiveTongueGate();
    const extent = Size(32, 32);
    const guide = Rect.fromLTRB(14, 0, 36, 32);

    final strongest = await detector.detect(frame);
    final framed = await detector.detect(
      frame,
      preferred: (candidate) => gate.fitsGuide(
        liveTongueBox(candidate, extent, extent, mirror: false),
        guide,
        candidate.confidence,
      ),
    );
    expect(strongest?.box.left, 3);
    expect(framed?.box.left, 20);
  });
}

class _TwoTongueRunner implements TensorRunner {
  @override
  Future<TensorData> run(Float32List values, Int32List shape) async =>
      TensorData(
        values: Float32List.fromList([
          3,
          5,
          14,
          26,
          .96,
          0,
          20,
          5,
          28,
          26,
          .80,
          0,
          double.nan,
          5,
          26,
          30,
          .98,
          0,
          20,
          5,
          28,
          26,
          double.nan,
          0,
        ]),
        shape: Int32List.fromList([1, 4, 6]),
      );

  @override
  void close() {}
}
