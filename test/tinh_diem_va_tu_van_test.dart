import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/data/bang_hoi_va_trong_so.dart';
import 'package:mobileapp/engine/tinh_diem_va_tu_van.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/model/nguoi_duoc_danh_gia.dart';
import 'package:mobileapp/ui/man_hinh_ket_qua.dart';

void main() {
  final questions = WeightedQuestionnaire.questions;

  const maxAnswers = <int, Set<String>>{
    1: {'reflux', 'gastritis', 'indigestion'},
    2: {'sinus', 'nose', 'tonsil', 'lung'},
    3: {'diabetes', 'renal', 'liver'},
    4: {'dryMed', 'otherMed'},
    5: {'food', 'smoke', 'fast', 'stress'},
    6: {'never'},
    7: {'none'},
    9: {'gum'},
    10: {'late'},
    11: {'none'},
    12: {'years'},
    13: {'indirect'},
    14: {'morning'},
    15: {'gum', 'calculus', 'dry', 'cavity', 'wisdom', 'device', 'lesion'},
    16: {'heavy'},
    17: {'genetic'},
  };
  FullAssessmentResult assess(
    double? coverage,
    Set<int> selected,
  ) => WeightedAssessment.evaluate(
    tongue: TongueSegmentationModelOutput(posteriorCoveragePercent: coverage),
    answers: {
      for (final number in selected)
        if (maxAnswers.containsKey(number)) 'BC_Q$number': maxAnswers[number]!,
    },
  );

  test('Full form retains exactly 45 oral and 20 extra-oral points', () {
    expect(questions, hasLength(17));
    expect(questions.where((question) => question.trongso > 0), hasLength(10));
    final result = assess(100, {
      for (final q in questions) int.parse(q.id.substring(4)),
    });
    expect(result.oralRiskScore, 45);
    expect(result.extraOralRiskScore, 20);
    expect(result.imageRiskScore, 35);
    expect(result.weightedTotal, 100);
    expect(result.severityLevel, 3);
  });

  test(
    'zero-weight answers change guidance without raising the risk score',
    () {
      final result = assess(0, {9, 10, 13, 14, 16, 17});
      expect(result.weightedTotal, 0);
      expect(result.severityLevel, 0);
      expect(result.hasRedFlag, isFalse);
      expect(
        result.treatmentAdviceSteps.any((s) => s.contains('tiền sử')),
        isTrue,
      );
      expect(result.nextRecheckDays, 7);
      expect(assess(null, {15}).weightedTotal, isNull);
    },
  );

  test('new scores round-trip through assessment history', () {
    final result = assess(80, {1, 15});
    final restored = AssessmentHistoryRepository.deserializeResult(
      AssessmentHistoryRepository.serializeResult(result),
    )!;
    expect(restored.usesWeightedQuestionnaire, isTrue);
    expect(restored.weightedTotal, 59);
    expect(restored.severityLevel, 2);
    expect(restored.tongueSegmentation?.posteriorCoveragePercent, 80);
  });

  testWidgets('Follow-up and missing data remain readable with larger text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.reset);
    for (final followUp in [false, true]) {
      final result = FullAssessmentResult(
        id: followUp ? 'repeat' : 'incomplete',
        previousAssessmentId: followUp ? 'first' : null,
        usesWeightedQuestionnaire: true,
        severityTitle: followUp
            ? 'Bạn ghi nhận cải thiện nhẹ'
            : 'Chưa đủ dữ liệu ảnh để xếp mức',
        imageRiskScore: followUp ? 11 : null,
        consultationIntro: 'Bạn đã duy trì các gợi ý và bắt đầu thấy thay đổi.',
        aiExplanation: followUp ? 'Lần theo dõi gần nhất ghi nhận 33,2%.' : '',
        nextRecheckDays: followUp ? 2 : 7,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 600),
                textScaler: TextScaler.linear(2),
              ),
              child: BreathCareResultScreen(
                result: result,
                onBackToHome: () {},
                onStartNewAssessment: () {},
                onShowVisitGuidance: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(followUp ? 'Tiến triển tự đánh giá' : 'Mức độ'),
        findsOneWidget,
      );
      expect(find.text(result.severityTitle), findsOneWidget);
      expect(find.text('Nhấn để xem'), findsNothing);
      expect(find.text('Chưa có ảnh phân tích'), findsOneWidget);
      expect(
        find.text(
          followUp
              ? 'Lần theo dõi gần nhất ghi nhận 33,2%.'
              : 'Chưa đủ dữ liệu để phân tích chi tiết.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp(r'/ (100|65|45|35|20)\b|trọng số')),
        findsNothing,
      );
      expect(
        find.text('Đánh giá lại sau ${result.nextRecheckDays} ngày'),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('Đánh giá lại')).dy,
        closeTo(tester.getCenter(find.text('Liên hệ bác sĩ')).dy, 1),
      );
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'Overview and consultation present findings and suggestions without weights',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareResultScreen(
              result: assess(80, {1, 15}),
              assessedPerson: const AssessmentPerson(
                name: 'Nguyễn An',
                ageGroup: '18-34',
                gender: 'female',
                occupation: 'Giáo viên',
                isSelf: false,
                confirmedAt: 1,
              ),
              onBackToHome: () {},
              onStartNewAssessment: () {},
              onShowVisitGuidance: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ước tính'), findsNothing);
      expect(find.text('Tư vấn'), findsNothing);
      const headings = [
        'Mức độ',
        'Ảnh phân tích',
        'Phân tích kết quả',
        'Kết quả này có ý nghĩa gì?',
        'Gợi ý dành cho bạn',
      ];
      final positions = headings
          .map((heading) => tester.getTopLeft(find.text(heading)).dy)
          .toList();
      expect(positions, orderedEquals([...positions]..sort()));
      expect(find.text('Nguy cơ cao'), findsOneWidget);
      expect(
        find.text('Kết quả ghi nhận dấu hiệu cần được bác sĩ kiểm tra.'),
        findsOneWidget,
      );
      final weights = find.textContaining(
        RegExp(r'/ (100|65|45|35|20)\b|trọng số|điểm ảnh thấp'),
      );
      expect(weights, findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final more = find.textContaining('Xem thêm (');
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Thu gọn'), findsOneWidget);
      expect(weights, findsNothing);
      await tester.tap(find.text('Liên hệ bác sĩ'));
      await tester.pumpAndSettle();
      expect(find.text('Tư vấn'), findsOneWidget);
      expect(find.text('Phân tích'), findsNothing);
      expect(find.text('Chào Nguyễn An'), findsOneWidget);
      expect(weights, findsNothing);
      expect(find.text('Nguy cơ cao'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.ensureVisible(
        find.textContaining('Đánh giá lại sau 7 ngày'),
      );
      expect(find.text('Lịch chăm sóc'), findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Kết quả đánh giá'), findsOneWidget);
      expect(find.text('Phân tích kết quả'), findsOneWidget);
      expect(find.text('Thu gọn'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
