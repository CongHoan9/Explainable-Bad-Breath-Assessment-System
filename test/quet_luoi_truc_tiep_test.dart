import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/quet_luoi_truc_tiep.dart';
import 'package:mobileapp/engine/vision/bo_chuyen_doi_mo_hinh_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/ui/man_hinh_chup_anh.dart';

void main() {
  group('Live tracking', () {
    const guide = Rect.fromLTWH(0, 0, 200, 250);
    const tongue = Rect.fromLTWH(50, 45, 100, 160);
    late LiveTongueGate gate;
    setUp(() => gate = LiveTongueGate());
    LiveTongueStatus scan(int ms, {double score = .92, Rect box = tongue}) =>
        gate.check(box, guide, score, Duration(milliseconds: ms));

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
        scan(170);
        final before = gate.progress;
        expect(scan(330, score: .72), LiveTongueStatus.searching);
        expect(gate.recovering, isTrue);
        expect(gate.progress, before);
        expect(scan(500), LiveTongueStatus.steady);
        expect(scan(550), LiveTongueStatus.capture);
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
      scan(280);
      scan(460);
      expect(scan(600, score: .79), LiveTongueStatus.searching);
      expect(scan(720, score: .79), LiveTongueStatus.searching);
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
        scan(160);
        scan(320);
        scan(500, score: score, box: box);
        expect(gate.progress, 0);
      }
      scan(600);
      scan(760);
      scan(920);
      scan(1100, score: .72);
      expect(scan(1421), LiveTongueStatus.steady);
      expect(gate.progress, 0);
    });

    test('Movement does not count as the first sharp sample', () {
      scan(0);
      expect(
        scan(170, box: tongue.shift(const Offset(20, 0))),
        LiveTongueStatus.moving,
      );
      scan(340);
      scan(510);
      expect(scan(680), LiveTongueStatus.steady);
      expect(scan(850), LiveTongueStatus.capture);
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

  test('Auto capture waits for four stable boxes and rejects short or clipped tongues', () {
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
    expect(check(centered, 525), LiveTongueStatus.steady);
    expect(check(centered, 750), LiveTongueStatus.steady);
    expect(gate.progress, closeTo(2 / 3, .001));
    expect(check(centered, 799), LiveTongueStatus.steady);
    expect(check(centered, 800), LiveTongueStatus.capture);
    expect(check(null, 1180), LiveTongueStatus.searching);
    expect(check(centered, 1210), LiveTongueStatus.steady);
    expect(
      check(centered.shift(const Offset(16, 0)), 1440),
      LiveTongueStatus.moving,
    );
    expect(check(centered, 2400), LiveTongueStatus.steady);
  });

  test('Stable scans target 500 ms even when a frame arrives late', () {
    final gate = LiveTongueGate();
    const guide = Rect.fromLTWH(60, 90, 180, 240);
    const box = Rect.fromLTWH(100, 134, 100, 152);
    LiveTongueStatus check(int ms) =>
        gate.check(box, guide, .92, Duration(milliseconds: ms));
    expect(check(0), LiveTongueStatus.steady);
    expect(gate.nextStableScan.inMicroseconds, 166666);
    expect(check(200), LiveTongueStatus.steady);
    expect(gate.nextStableScan.inMilliseconds, 350);
    expect(check(350), LiveTongueStatus.steady);
    expect(gate.nextStableScan.inMilliseconds, 500);
    expect(check(500), LiveTongueStatus.capture);
    gate.reset();
    expect(check(600), LiveTongueStatus.steady);
    expect(check(850), LiveTongueStatus.steady);
    expect(check(1100), LiveTongueStatus.steady);
    expect(check(1133), LiveTongueStatus.capture);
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
      gate.check(detectorBox, guide, .92, const Duration(milliseconds: 225)),
      LiveTongueStatus.steady,
    );
    expect(
      gate.check(detectorBox, guide, .92, const Duration(milliseconds: 450)),
      LiveTongueStatus.steady,
    );
    expect(
      gate.check(detectorBox, guide, .92, const Duration(milliseconds: 830)),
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
