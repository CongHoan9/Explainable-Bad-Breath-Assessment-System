import 'dart:typed_data';

import '../model/questionnaire_models.dart';

/// Nhận diện chiều của lưỡi
enum TongueOrientation { normal, inverted, rotatedHorizontal, unknown }

/// Trạng thái nằm trong khung ngắm
enum InFrameStatus { withinFrame, outOfBounds, notDetected }

/// Trạng thái căn chỉnh trọng tâm
enum AlignmentStatus {
  centered,
  misalignedLeft,
  misalignedRight,
  misalignedTop,
  misalignedBottom,
}

/// Trạng thái độ bao quát giải phẫu (Completeness)
enum CompletenessStatus {
  optimalFullCoverage,
  baseTruncated,
  apexTruncated,
  tooFar,
  tooClose,
}

/// Kết quả đánh giá từ mô hình AI siêu nhẹ
class EvaluationResult {
  final bool isPassed;
  final TongueOrientation orientation;
  final InFrameStatus inFrameStatus;
  final AlignmentStatus alignment;
  final CompletenessStatus completeness;
  final bool isTongueDetected;
  final bool isAlignedProperly;
  final bool isFullCoverage;
  final bool isCorrectOrientation;
  final bool isSharp;
  final bool isLightingGood;
  final double sharpnessScore;
  final double brightnessScore;
  final double coverageRatio;
  final double centroidX;
  final double centroidY;
  final String statusTitle;
  final String? rejectionReason;

  const EvaluationResult({
    this.isPassed = true,
    this.orientation = TongueOrientation.normal,
    this.inFrameStatus = InFrameStatus.withinFrame,
    this.alignment = AlignmentStatus.centered,
    this.completeness = CompletenessStatus.optimalFullCoverage,
    this.isTongueDetected = true,
    this.isAlignedProperly = true,
    this.isFullCoverage = true,
    this.isCorrectOrientation = true,
    this.isSharp = true,
    this.isLightingGood = true,
    this.sharpnessScore = 90.0,
    this.brightnessScore = 140.0,
    this.coverageRatio = 0.45,
    this.centroidX = 0.5,
    this.centroidY = 0.5,
    this.statusTitle = 'Ảnh đạt chuẩn chất lượng',
    this.rejectionReason,
  });

  EvaluationResult copyWith({
    bool? isPassed,
    TongueOrientation? orientation,
    InFrameStatus? inFrameStatus,
    AlignmentStatus? alignment,
    CompletenessStatus? completeness,
    bool? isTongueDetected,
    bool? isAlignedProperly,
    bool? isFullCoverage,
    bool? isCorrectOrientation,
    bool? isSharp,
    bool? isLightingGood,
    double? sharpnessScore,
    double? brightnessScore,
    double? coverageRatio,
    double? centroidX,
    double? centroidY,
    String? statusTitle,
    String? rejectionReason,
  }) {
    return EvaluationResult(
      isPassed: isPassed ?? this.isPassed,
      orientation: orientation ?? this.orientation,
      inFrameStatus: inFrameStatus ?? this.inFrameStatus,
      alignment: alignment ?? this.alignment,
      completeness: completeness ?? this.completeness,
      isTongueDetected: isTongueDetected ?? this.isTongueDetected,
      isAlignedProperly: isAlignedProperly ?? this.isAlignedProperly,
      isFullCoverage: isFullCoverage ?? this.isFullCoverage,
      isCorrectOrientation: isCorrectOrientation ?? this.isCorrectOrientation,
      isSharp: isSharp ?? this.isSharp,
      isLightingGood: isLightingGood ?? this.isLightingGood,
      sharpnessScore: sharpnessScore ?? this.sharpnessScore,
      brightnessScore: brightnessScore ?? this.brightnessScore,
      coverageRatio: coverageRatio ?? this.coverageRatio,
      centroidX: centroidX ?? this.centroidX,
      centroidY: centroidY ?? this.centroidY,
      statusTitle: statusTitle ?? this.statusTitle,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }

  CameraQualityAssessment toCameraQualityAssessment() {
    return CameraQualityAssessment(
      isSharp: isSharp,
      sharpnessScore: sharpnessScore,
      isLightingGood: isLightingGood,
      brightnessScore: brightnessScore,
      isAlignedProperly:
          isAlignedProperly && isCorrectOrientation && isFullCoverage,
      alignmentMessage:
          rejectionReason ?? 'Lưỡi đúng chiều, đúng vị trí và bao quát đầy đủ',
      isStable: true,
    );
  }
}

/// =========================================================================
/// MÔ HÌNH AI SIÊU NHẸ ĐÁNH GIÁ VỊ TRÍ, CHIỀU & ĐỘ BAO QUÁT LƯỠI
/// (ULTRA-LIGHTWEIGHT POST-CAPTURE TONGUE AI MODEL - STOCKFISH ZERO-ALLOCATION)
/// =========================================================================
/// Tuân thủ docs/Gemini.md:
/// - Cấp phát tĩnh 1 lần (Pre-allocation Arena Pattern) cho bộ đệm 192x192.
/// - Mảng phẳng 1D (`Int32List`), `@pragma('vm:prefer-inline')`, không cấp phát rác GC.
class LightweightTongueQualityModel {
  const LightweightTongueQualityModel._();

  static const int processWidth = 192;
  static const int processHeight = 192;
  static const int totalPixels = processWidth * processHeight;

  static const double minTongueCoverage = 0.10;
  static const double maxTongueCoverage = 0.78;
  static const double centroidToleranceX = 0.18;
  static const double centroidToleranceY = 0.22;
  static const double minSharpnessScore = 35.0;
  static const double minBrightness = 45.0;
  static const double maxBrightness = 230.0;

  // Bộ đệm cấp phát tĩnh 1 lần theo chuẩn Stockfish Arena Pattern (Gemini.md Mục 1)
  static final Int32List _staticRowCounts = Int32List(processHeight);
  static final Int32List _staticColCounts = Int32List(processWidth);
  static final Int32List _staticGray = Int32List(totalPixels);

  @pragma('vm:prefer-inline')
  static int _absInt(int v) {
    final mask = v >> 31;
    return (v + mask) ^ mask;
  }

  /// Phân tích ảnh chụp trực tiếp từ mảng màu phẳng ARGB (Zero-Allocation khi kích thước 192x192)
  static EvaluationResult evaluatePixels(
    Int32List pixels,
    int width,
    int height,
  ) {
    assert(width > 0 && height > 0, 'Kích thước ảnh phải > 0');
    assert(
      pixels.length >= width * height,
      'Buffer pixel nhỏ hơn width*height',
    );

    final useStaticArena = (width == processWidth && height == processHeight);
    final rowCounts = useStaticArena ? _staticRowCounts : Int32List(height);
    final colCounts = useStaticArena ? _staticColCounts : Int32List(width);
    final gray = useStaticArena ? _staticGray : Int32List(width * height);

    if (useStaticArena) {
      rowCounts.fillRange(0, height, 0);
      colCounts.fillRange(0, width, 0);
    }

    var tonguePixels = 0;
    var sumX = 0;
    var sumY = 0;
    var totalLuminance = 0;

    var minX = width;
    var maxX = 0;
    var minY = height;
    var maxY = 0;

    var idx = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final rgb = pixels[idx];
        final r = (rgb >> 16) & 0xFF;
        final g = (rgb >> 8) & 0xFF;
        final b = rgb & 0xFF;

        // Độ sáng BT.601
        final lum = ((r * 77) + (g * 150) + (b * 29)) >> 8;
        gray[idx] = lum;
        totalLuminance += lum;

        final isTongueTissue =
            (r >= 78 && r > g + 14 && r > b + 18 && lum >= 40 && lum <= 225) ||
            (lum >= 115 && _absInt(r - g) <= 28 && r > b + 14);

        if (isTongueTissue) {
          tonguePixels++;
          sumX += x;
          sumY += y;
          rowCounts[y]++;
          colCounts[x]++;

          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
        idx++;
      }
    }

    final totalPixelsCount = width * height;
    final coverageRatio = tonguePixels / totalPixelsCount;
    final avgBrightness = totalLuminance / totalPixelsCount;
    final isTongueDetected = coverageRatio >= minTongueCoverage;

    if (!isTongueDetected) {
      return EvaluationResult(
        isPassed: false,
        orientation: TongueOrientation.unknown,
        inFrameStatus: InFrameStatus.notDetected,
        alignment: AlignmentStatus.centered,
        completeness: CompletenessStatus.tooFar,
        isTongueDetected: false,
        isAlignedProperly: false,
        isFullCoverage: false,
        isCorrectOrientation: false,
        isSharp: false,
        isLightingGood:
            avgBrightness >= minBrightness && avgBrightness <= maxBrightness,
        sharpnessScore: 15.0,
        brightnessScore: avgBrightness,
        coverageRatio: coverageRatio,
        centroidX: 0.5,
        centroidY: 0.5,
        statusTitle: 'Không tìm thấy bề mặt lưỡi',
        rejectionReason: 'AI không phát hiện thấy bề mặt lưỡi trong ảnh. Hãy hướng camera thẳng vào miệng và đưa lưỡi ra tự nhiên.',
      );
    }

    final centroidX = (sumX / tonguePixels) / width;
    final centroidY = (sumY / tonguePixels) / height;

    final tongueWidth = maxX - minX + 1;
    final tongueHeight = maxY - minY + 1;

    final thirdHeight = (tongueHeight ~/ 3) < 1 ? 1 : (tongueHeight ~/ 3);
    final topLimit = minY + thirdHeight;
    final bottomStart = maxY - thirdHeight;

    var massTop = 0;
    var massBottom = 0;
    for (var y = minY; y < topLimit; y++) {
      massTop += rowCounts[y];
    }
    for (var y = bottomStart; y <= maxY; y++) {
      massBottom += rowCounts[y];
    }

    final TongueOrientation orientation;
    if (tongueWidth > tongueHeight * 1.35) {
      orientation = TongueOrientation.rotatedHorizontal;
    } else if (massBottom > massTop * 1.30) {
      orientation = TongueOrientation.inverted;
    } else {
      orientation = TongueOrientation.normal;
    }
    final isCorrectOrientation = orientation == TongueOrientation.normal;

    final CompletenessStatus completeness;
    if (minY <= 3 && rowCounts[minY] > 12) {
      completeness = CompletenessStatus.baseTruncated;
    } else if (maxY >= height - 4 && rowCounts[maxY] > 12) {
      completeness = CompletenessStatus.apexTruncated;
    } else if (coverageRatio < minTongueCoverage) {
      completeness = CompletenessStatus.tooFar;
    } else if (coverageRatio > maxTongueCoverage ||
        (minX <= 2 && maxX >= width - 3)) {
      completeness = CompletenessStatus.tooClose;
    } else {
      completeness = CompletenessStatus.optimalFullCoverage;
    }
    final isFullCoverage =
        completeness == CompletenessStatus.optimalFullCoverage;

    final AlignmentStatus alignment;
    if (centroidX < 0.5 - centroidToleranceX) {
      alignment = AlignmentStatus.misalignedLeft;
    } else if (centroidX > 0.5 + centroidToleranceX) {
      alignment = AlignmentStatus.misalignedRight;
    } else if (centroidY < 0.5 - centroidToleranceY) {
      alignment = AlignmentStatus.misalignedTop;
    } else if (centroidY > 0.5 + centroidToleranceY) {
      alignment = AlignmentStatus.misalignedBottom;
    } else {
      alignment = AlignmentStatus.centered;
    }

    final inFrameStatus =
        (alignment == AlignmentStatus.centered &&
            minX >= 4 &&
            maxX <= width - 5 &&
            minY >= 4 &&
            maxY <= height - 5)
        ? InFrameStatus.withinFrame
        : InFrameStatus.outOfBounds;

    final isAlignedProperly =
        alignment == AlignmentStatus.centered &&
        inFrameStatus == InFrameStatus.withinFrame;

    final sharpnessVariance = _calculateLaplacianVariance(gray, width, height);
    final isSharp = sharpnessVariance >= minSharpnessScore;
    final isLightingGood =
        avgBrightness >= minBrightness && avgBrightness <= maxBrightness;

    final isPassed =
        isTongueDetected &&
        isCorrectOrientation &&
        isAlignedProperly &&
        isFullCoverage &&
        isSharp &&
        isLightingGood;

    String statusTitle;
    String? rejectionReason;

    if (!isCorrectOrientation) {
      if (orientation == TongueOrientation.inverted) {
        statusTitle = 'Lưỡi bị ngược chiều';
        rejectionReason = 'Lưỡi đang bị chụp ngược chiều, đầu lưỡi quay lên trên. Vui lòng chụp sao cho cuống lưỡi ở trên và đầu lưỡi hướng xuống dưới.';
      } else if (orientation == TongueOrientation.rotatedHorizontal) {
        statusTitle = 'Lưỡi bị nghiêng nằm ngang';
        rejectionReason = 'Lưỡi đang bị nghiêng hoặc nằm ngang. Vui lòng giữ thẳng điện thoại theo chiều dọc.';
      } else {
        statusTitle = 'Chưa đúng chiều chụp';
        rejectionReason = 'Vui lòng giữ thẳng điện thoại và đưa lưỡi ra tự nhiên theo phương thẳng đứng.';
      }
    } else if (!isFullCoverage) {
      switch (completeness) {
        case CompletenessStatus.baseTruncated:
          statusTitle = 'Bị khuất cuống lưỡi';
          rejectionReason = 'Bề mặt cuống lưỡi bị khuất hoặc cắt mất ở mép trên. Vui lòng há to miệng hơn và hạ camera xuống một chút để lấy trọn cuống lưỡi.';
          break;
        case CompletenessStatus.apexTruncated:
          statusTitle = 'Bị cắt mất đầu lưỡi';
          rejectionReason = 'Đầu lưỡi bị cắt mất ở mép dưới khung hình. Vui lòng nâng nhẹ camera lên để lấy trọn vẹn đỉnh lưỡi.';
          break;
        case CompletenessStatus.tooFar:
          statusTitle = 'Khoảng cách chụp quá xa';
          rejectionReason =
              'Khoảng cách chụp quá xa. Vui lòng đưa camera lại gần miệng hơn.';
          break;
        case CompletenessStatus.tooClose:
          statusTitle = 'Khoảng cách chụp quá gần';
          rejectionReason = 'Khoảng cách chụp quá gần làm tràn khung hình. Vui lòng lùi camera lại một chút để bao quát toàn bộ thân lưỡi.';
          break;
        default:
          statusTitle = 'Chưa bao quát hết bề mặt lưỡi';
          rejectionReason = 'Ảnh chưa thấy toàn bộ lưỡi.';
      }
    } else if (!isAlignedProperly) {
      switch (alignment) {
        case AlignmentStatus.misalignedLeft:
          statusTitle = 'Lưỡi bị lệch sang bên trái';
          rejectionReason = 'Lưỡi bị lệch hẳn sang bên trái khung ngắm. Vui lòng đưa lưỡi về chính giữa tâm khung hình.';
          break;
        case AlignmentStatus.misalignedRight:
          statusTitle = 'Lưỡi bị lệch sang bên phải';
          rejectionReason = 'Lưỡi bị lệch hẳn sang bên phải khung ngắm. Vui lòng đưa lưỡi về chính giữa tâm khung hình.';
          break;
        case AlignmentStatus.misalignedTop:
          statusTitle = 'Lưỡi bị đặt quá cao';
          rejectionReason = 'Lưỡi bị đặt quá cao so với tâm khung ngắm. Vui lòng hạ thấp camera.';
          break;
        case AlignmentStatus.misalignedBottom:
          statusTitle = 'Lưỡi bị đặt quá thấp';
          rejectionReason = 'Lưỡi bị đặt quá thấp so với tâm khung ngắm. Vui lòng nâng cao camera.';
          break;
        default:
          statusTitle = 'Lưỡi lệch ngoài khung ngắm';
          rejectionReason = 'Bề mặt lưỡi nằm ngoài vùng chỉ dẫn y khoa. Vui lòng căn chỉnh lại.';
      }
    } else if (!isSharp) {
      statusTitle = 'Ảnh chụp bị mờ nét';
      rejectionReason = 'Ảnh chụp bị rung hoặc mờ nét. Hãy giữ yên máy trong 1 giây khi bấm chụp.';
    } else if (!isLightingGood) {
      final lightDesc = avgBrightness < minBrightness
          ? 'quá tối'
          : 'bị lóa sáng';
      statusTitle = 'Ánh sáng chưa đạt';
      rejectionReason =
          'Môi trường chụp $lightDesc. Vui lòng hướng mặt về nguồn sáng tự nhiên, không bật đèn flash quá gần.';
    } else {
      statusTitle = 'Ảnh đạt chuẩn chất lượng';
      rejectionReason = null;
    }

    return EvaluationResult(
      isPassed: isPassed,
      orientation: orientation,
      inFrameStatus: inFrameStatus,
      alignment: alignment,
      completeness: completeness,
      isTongueDetected: isTongueDetected,
      isAlignedProperly: isAlignedProperly,
      isFullCoverage: isFullCoverage,
      isCorrectOrientation: isCorrectOrientation,
      isSharp: isSharp,
      isLightingGood: isLightingGood,
      sharpnessScore: sharpnessVariance.clamp(0.0, 100.0),
      brightnessScore: avgBrightness,
      coverageRatio: coverageRatio,
      centroidX: centroidX,
      centroidY: centroidY,
      statusTitle: statusTitle,
      rejectionReason: rejectionReason,
    );
  }

  @pragma('vm:prefer-inline')
  static double _calculateLaplacianVariance(
    Int32List gray,
    int width,
    int height,
  ) {
    var sum = 0.0;
    var sumSq = 0.0;
    var count = 0;

    for (var y = 1; y < height - 1; y++) {
      final yOffset = y * width;
      final yAbove = (y - 1) * width;
      final yBelow = (y + 1) * width;

      for (var x = 1; x < width - 1; x++) {
        final center = gray[yOffset + x];
        final lap =
            gray[yAbove + x] +
            gray[yBelow + x] +
            gray[yOffset + (x - 1)] +
            gray[yOffset + (x + 1)] -
            (center << 2);

        final lapVal = lap.toDouble();
        sum += lapVal;
        sumSq += lapVal * lapVal;
        count++;
      }
    }

    if (count == 0) return 0.0;
    final mean = sum / count;
    final variance = (sumSq / count) - (mean * mean);
    final res = variance / 8.0;
    return res < 0.0 ? 0.0 : res;
  }
}
