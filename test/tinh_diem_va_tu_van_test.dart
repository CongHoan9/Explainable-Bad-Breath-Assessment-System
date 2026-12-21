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

  test('Short form retains exactly 45 oral and 20 extra-oral points', () {
    expect(questions, hasLength(14));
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
      expect(result.nextRecheckDays, 15);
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

  testWidgets(
    'doctor button opens a separate consultation page with the three point groups',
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
      await tester.tap(find.text('Phân tích'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liên hệ bác sĩ'));
      await tester.pumpAndSettle();
      expect(find.text('Tư vấn'), findsOneWidget);
      expect(find.text('Phân tích'), findsNothing);
      expect(find.text('Chào Nguyễn An'), findsOneWidget);
      expect(find.text('59 / 100 điểm'), findsOneWidget);
      expect(find.text('28 / 35'), findsOneWidget);
      expect(find.text('28 / 45'), findsOneWidget);
      expect(find.text('3 / 20'), findsOneWidget);
      await tester.ensureVisible(
        find.textContaining('Đánh giá lại sau 15 ngày'),
      );
      expect(find.text('Lịch chăm sóc'), findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Kết quả đánh giá'), findsOneWidget);
      expect(find.text('Rêu lưỡi theo từng vùng'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
