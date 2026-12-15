import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/database/breath_care_database.dart';
import 'package:mobileapp/data/database/breath_care_schema.dart';
import 'package:mobileapp/data/history/assessment_history_models.dart';
import 'package:mobileapp/data/history/assessment_history_repository.dart';
import 'package:mobileapp/data/weighted_questionnaire.dart';
import 'package:mobileapp/engine/weighted_assessment.dart';
import 'package:mobileapp/model/assessment_person.dart';
import 'package:mobileapp/model/questionnaire_models.dart';
import 'package:mobileapp/ui/breath_care_quiz_screen.dart';
import 'package:mobileapp/ui/breath_care_result_screen.dart';

const owner = AssessmentPerson(
  name: 'An',
  ageGroup: '18-34',
  gender: 'female',
  isSelf: true,
  confirmedAt: 1,
);
const relative = AssessmentPerson(
  name: 'An',
  ageGroup: '18-34',
  gender: 'female',
  isSelf: false,
  confirmedAt: 2,
  familyMemberId: 'a',
);
const prior = AssessmentHistorySummary(
  id: 'first',
  timestamp: 1000,
  severityLevel: 1,
  severityTitle: '',
  averageCoveragePercentage: 44,
  primaryCause: '',
  person: owner,
  posteriorCoverage: 65,
);
FullAssessmentResult initial(double? coverage, Map<int, Set<String>> changes) =>
    WeightedAssessment.evaluate(
      person: owner,
      tongue: TongueSegmentationModelOutput(posteriorCoveragePercent: coverage),
      answers: {
        'BC_Q11': {'tongue', 'water'},
        for (final e in changes.entries) 'BC_Q${e.key}': e.value,
      },
    );
FullAssessmentResult follow(
  Map<int, String> changes, {
  double? coverage = 10,
  AssessmentHistorySummary previous = prior,
}) {
  final options = {
    1: 'short',
    2: 'all',
    3: 'light',
    4: 'better',
    5: 'none',
    6: 'no',
    7: 'none',
    8: 'daily',
    9: 'twice',
    10: 'after',
    11: 'none',
    12: 'none',
    13: 'unknown',
    ...changes,
  };
  return WeightedAssessment.evaluate(
    person: owner,
    previous: previous,
    tongue: TongueSegmentationModelOutput(posteriorCoveragePercent: coverage),
    answers: {
      for (final e in options.entries) 'BC_R${e.key}': {e.value},
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final full = WeightedQuestionnaire.questions;
  final repeat = WeightedQuestionnaire.followUpQuestions;

  testWidgets('at day 14 the primary action switches to follow-up', (
    tester,
  ) async {
    for (final days in [13, 14]) {
      final record = AssessmentHistorySummary(
        id: 'old',
        timestamp: DateTime.now()
            .subtract(Duration(days: days))
            .millisecondsSinceEpoch,
        severityLevel: 0,
        severityTitle: '',
        averageCoveragePercentage: 10,
        primaryCause: '',
        person: owner,
      );
      bool? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await chooseQuestionnaire(context, record);
                },
                child: const Text('Chọn'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          days == 14 ? 'Bảng hỏi quay lại' : 'Bảng hỏi đầy đủ',
        ),
      );
      await tester.pumpAndSettle();
      expect(picked, days == 14);
    }
  });
  testWidgets('first survey requires each detail and removes stale answers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreathCareQuizScreen(onBack: () {}, onCompleteQuiz: (a) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('BẢNG HỎI LẦN ĐẦU'), findsOneWidget);
    Future<void> tap(Finder item) async {
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('quiz_header_q_5')));
    await tap(find.text('Dị ứng, ghi rõ'));
    await tap(find.text('Khác, ghi rõ'));
    await tester.enterText(find.byKey(const ValueKey('BC_Q5_allergy')), '  ');
    await tester.enterText(find.byKey(const ValueKey('BC_Q5_other')), 'ngủ ít');
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn (0)'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('BC_Q5_allergy')),
      'phấn hoa',
    );
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn (1)'), findsOneWidget);
    await tap(find.text('Không có vấn đề nào'));
    expect(find.byType(TextFormField), findsNothing);
    await tap(find.text('Khác, ghi rõ'));
    expect(find.text('ngủ ít'), findsNothing);
    expect(find.text('Đã chọn (0)'), findsOneWidget);
  });
  test('all written questions, exclusive choices and brush skips', () {
    expect(full.length, 17);
    expect(repeat.length, 13);
    for (final q in [...full, ...repeat]) {
      expect(q.luachon.map((o) => o.id).toSet(), hasLength(q.luachon.length));
      for (final o in q.luachon) {
        expect(q.validateSelection({o.id}), isTrue);
        if (o.requiresDetail) expect(q.isComplete({o.id}, '  '), isFalse);
        if (o.isExclusiveNone) {
          expect(
            q.validateSelection({o.id, q.luachon.firstWhere((i) => i != o).id}),
            isFalse,
          );
        }
      }
    }
    final skipped = WeightedQuestionnaire.visible(full, {
      'BC_Q7': {'none'},
    });
    expect(skipped, hasLength(14));
    expect(skipped[7].id, 'BC_Q11');
    expect(
      WeightedQuestionnaire.visible(repeat, {
        'BC_R9': {'none'},
      })[9].id,
      'BC_R11',
    );
  });
  test('one score per group and two independent missing tools', () {
    expect(
      initial(0, {
        1: {'ibd'},
        5: {'allergy'},
      }).weightedTotal,
      0,
    );
    expect(
      initial(0, {
        1: {'gastritis', 'indigestion'},
        2: {'sinus', 'nose'},
        3: {'liver', 'renal'},
      }).extraOralRiskScore,
      4.5,
    );
    expect(
      initial(0, {
        4: {'dryMed'},
        6: {'rare'},
      }).extraOralRiskScore,
      1.7,
    );
    expect(
      initial(0, {
        15: {'wisdom', 'cavity'},
      }).oralRiskScore,
      2.5,
    );
    expect(
      initial(0, {
        11: {'rinse'},
      }).oralRiskScore,
      10,
    );
    expect(
      initial(0, {
        11: {'water', 'floss'},
      }).oralRiskScore,
      5,
    );
    expect(
      initial(0, {
        11: {'tongue'},
      }).oralRiskScore,
      5,
    );
    expect(
      initial(0, {
        7: {'none'},
        8: {'before'},
      }).oralRiskScore,
      7,
    );
    expect(
      initial(0, {
        7: {'less'},
        8: {'before'},
      }).oralRiskScore,
      4.5,
    );
    expect(
      initial(0, {
        7: {'twice'},
        8: {'before'},
      }).oralRiskScore,
      1.5,
    );
  });
  test('risk boundaries and initial advice routes', () {
    expect(initial(null, {}).weightedTotal, isNull);
    expect(initial(58, {}).severityLevel, 0);
    expect(initial(60, {}).severityLevel, 1);
    expect(
      initial(100, {
        11: {'none'},
      }).severityLevel,
      1,
    );
    expect(
      initial(100, {
        11: {'none'},
        5: {'food'},
      }).severityLevel,
      2,
    );
    expect(
      initial(100, {
        11: {'none'},
        15: {'gum', 'calculus', 'dry'},
        1: {'reflux'},
      }).severityLevel,
      2,
    );
    expect(
      initial(100, {
        11: {'none'},
        15: {'gum', 'calculus', 'dry'},
        1: {'reflux', 'gastritis'},
      }).severityLevel,
      3,
    );
    expect(
      initial(60, {
        15: {'gum', 'calculus', 'device'},
      }).consultationBranch,
      'Rêu lưỡi',
    );
    expect(
      initial(60, {
        11: {'none'},
        15: {'gum', 'lesion'},
      }).consultationBranch,
      'Hỗn hợp trong miệng',
    );
    expect(
      initial(10, {
        11: {'none'},
        15: {'gum', 'lesion'},
      }).consultationBranch,
      'Răng và nha chu',
    );
    expect(
      initial(10, {
        1: {'reflux'},
        2: {'tonsil', 'sinus', 'lung'},
      }).consultationBranch,
      'Ngoài khoang miệng',
    );
    expect(
      initial(10, {
        13: {'indirect'},
        16: {'heavy'},
      }).consultationBranch,
      contains('lo lắng'),
    );
    expect(
      initial(10, {
        13: {'indirect'},
      }).consultationBranch,
      'Theo dõi thêm',
    );
    expect(
      initial(0, {
        15: {'lesion'},
      }).hasRedFlag,
      isTrue,
    );
  });
  test(
    'four follow-up scripts, uncertainty, priority and no fabricated new total',
    () {
      final improved = follow({});
      expect(improved.weightedTotal, isNull);
      expect(improved.imageRiskScore, 3.5);
      expect(improved.aiExplanation, contains('-55,0'));
      expect(improved.consultationBranch, endsWith('R1'));
      expect(
        follow({2: 'some', 4: 'slight'}).consultationBranch,
        endsWith('R2'),
      );
      expect(follow({4: 'worse'}).consultationBranch, endsWith('R3'));
      expect(follow({2: 'none'}).consultationBranch, endsWith('R3'));
      expect(
        follow({3: 'none', 6: 'unsure'}).consultationBranch,
        endsWith('R4'),
      );
      expect(
        follow({3: 'none', 6: 'yes', 5: 'often'}).consultationBranch,
        isNot(endsWith('R4')),
      );
      expect(
        follow({}, coverage: null).consultationBranch,
        isNot(endsWith('R1')),
      );
      expect(
        follow({}, coverage: 70).consultationBranch,
        isNot(endsWith('R1')),
      );
      expect(follow({4: 'unknown'}).severityTitle, 'Chưa rõ tiến triển');
      expect(follow({7: 'lesion'}).hasRedFlag, isTrue);
      expect(follow({7: 'lesion'}).nextRecheckDays, 14);
      expect(
        follow({11: 'dryMed'}).treatmentAdviceSteps.join(),
        contains('Không tự ý'),
      );
      expect(
        () => WeightedAssessment.evaluate(
          tongue: const TongueSegmentationModelOutput(),
          answers: {},
          previous: prior,
          person: relative,
        ),
        throwsArgumentError,
      );
    },
  );
  test('SQLite matches person, retains baseline across three visits, saves exact points', () async {
    final db = await BreathCareDatabase.openInMemory();
    addTearDown(db.close);
    final repo = AssessmentHistoryRepository.withDatabase(db);
    final base = initial(65, {
      11: {'water'},
      15: {'cavity', 'wisdom'},
    });
    await repo.saveAssessmentAsync(
      base,
      person: owner,
      timestamp: 1000,
      questions: full,
      answers: {
        'BC_Q11': {'water'},
        'BC_Q15': {'cavity', 'wisdom'},
      },
    );
    final rows = await (await db.database).query(
      BreathCareSchema.tableAssessmentAnswers,
      orderBy: 'question_id',
    );
    expect(rows.map((row) => row['computed_score']), [5, 2.5]);
    expect(await repo.latestFor(relative), isNull);
    await repo.saveAssessmentAsync(
      initial(80, {}),
      person: relative,
      timestamp: 2000,
    );
    expect((await repo.latestFor(relative))!.posteriorCoverage, 80);
    final visit = follow({}, previous: (await repo.latestFor(owner))!);
    expect(visit.previousAssessmentId, base.id);
    await repo.saveAssessmentAsync(visit, person: owner, timestamp: 3000);
    final restored = (await repo.loadEntry(visit.id))!.item.fullResult;
    expect(restored.consultationIntro, visit.consultationIntro);
    expect(restored.consultationBranch, visit.consultationBranch);
    expect(restored.weightedTotal, isNull);
    final latest = (await repo.latestFor(owner))!;
    expect(latest.isFollowUp, isTrue);
    expect(latest.baselinePosteriorCoverage, 65);
    expect(
      follow({}, previous: latest, coverage: 5).aiExplanation,
      contains('-60,0'),
    );
  });
  testWidgets('follow-up report shows change and no oral score or risk total', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BreathCareConsultationPage(
          result: follow({}),
          person: owner,
          onShowVisitGuidance: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('-55,0'), findsOneWidget);
    expect(find.textContaining('/ 100'), findsNothing);
    expect(find.textContaining('/ 45'), findsNothing);
    expect(find.textContaining('/ 20'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'branch of follow-up quiz can be changed, skipped answer cleared, submit 12 answers',
    (tester) async {
      tester.view.physicalSize = const Size(390, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, Set<String>>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareQuizScreen(
              questions: repeat,
              onBack: () {},
              onCompleteQuiz: (a) => result = a,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BẢNG HỎI QUAY LẠI'), findsOneWidget);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('quiz_header_q_10')));
      await tap(find.text(repeat[9].luachon.first.noidung));
      await tap(find.byKey(const ValueKey('quiz_header_q_1')));
      for (final q in repeat) {
        if (q.id == 'BC_R10') continue;
        await tap(
          find.text(
            q.id == 'BC_R9'
                ? 'Không sử dụng bàn chải'
                : q.luachon.first.noidung,
          ),
        );
        await tap(
          find.text(q == repeat.last ? 'Xem bảng tổng hợp' : 'Câu tiếp theo'),
        );
      }
      await tap(find.byKey(const ValueKey('quiz_submit_btn')));
      expect(result, hasLength(12));
      expect(result, isNot(contains('BC_R10')));
      expect(tester.takeException(), isNull);
    },
  );
}
