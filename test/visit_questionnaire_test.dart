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
import 'package:mobileapp/ui/breath_care_history_screen.dart';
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

  test(
    'SQLite starts a new cycle on day 15, independently for each person',
    () async {
      final db = await BreathCareDatabase.openInMemory();
      addTearDown(db.close);
      final repo = AssessmentHistoryRepository.withDatabase(db);
      DateTime day(int n, [int h = 0]) => DateTime(2026, 12, 22 + n, h);
      Future<QuestionnaireCycle> cycle(AssessmentPerson person, int n) =>
          repo.cycleFor(person, now: day(n));
      expect((await cycle(owner, 0)).previous, isNull);
      final first = initial(65, {});
      await repo.saveAssessmentAsync(
        first,
        person: owner,
        timestamp: day(0, 21).millisecondsSinceEpoch,
      );
      expect((await cycle(owner, 0)).previous, isNull); // future record
      expect(
        (await repo.cycleFor(owner, now: day(0, 22))).previous!.id,
        first.id,
      );
      expect((await cycle(relative, 1)).previous, isNull);
      final other = initial(40, {});
      await repo.saveAssessmentAsync(
        other,
        person: relative,
        timestamp: day(7).millisecondsSinceEpoch,
      );
      final previous = (await cycle(owner, 13)).previous!;
      final visit = follow({}, previous: previous);
      await repo.saveAssessmentAsync(
        visit,
        person: owner,
        timestamp: day(13).millisecondsSinceEpoch,
      );
      // Rebuild the compact index from encrypted data without losing the
      // type of a visit or the family member ID.
      await (await db.database).update(BreathCareSchema.tableAssessments, {
        'history_summary': null,
      });
      final last = await cycle(owner, 14);
      expect(last.previous!.isFollowUp, isTrue);
      expect(last.previous!.baselinePosteriorCoverage, 65);
      expect(last.previous!.id, visit.id);
      expect(last.daysLeft, 1);
      expect(last.nextFullDate, day(15));
      final result = WeightedAssessment.evaluate(
        person: owner,
        previous: last.previous,
        daysUntilFull: last.daysLeft,
        tongue: const TongueSegmentationModelOutput(),
        answers: {},
      );
      expect(result.nextRecheckDays, 1);
      expect((await cycle(owner, 15)).previous, isNull);
      expect((await cycle(relative, 15)).previous!.id, other.id);
      expect((await cycle(owner, 16)).previous, isNull);
      final newBase = initial(12, {});
      await repo.saveAssessmentAsync(
        newBase,
        person: owner,
        timestamp: day(16).millisecondsSinceEpoch,
      );
      final fresh = await cycle(owner, 17);
      expect(fresh.previous!.id, newBase.id);
      expect(fresh.previous!.baselinePosteriorCoverage, 12);
      expect(fresh.nextFullDate, day(31));
      await repo.deleteAssessmentAsync(newBase.id);
      expect((await cycle(owner, 17)).previous, isNull);
      expect((await cycle(relative, 17)).previous!.id, other.id);
    },
  );

  test(
    'manual guest identity ignores spaces and case and separates relationships',
    () {
      AssessmentPerson guest(String name, String relationship) =>
          AssessmentPerson(
            name: name,
            relationship: relationship,
            isSelf: false,
            ageGroup: '',
            gender: 'unspecified',
            confirmedAt: 1,
          );
      final a = guest('Lê   An', ' Mẹ ');
      final b = guest('lê an', 'mẹ');
      expect(a.key, b.key);
      expect(a.filterKey, b.filterKey);
      expect(a.key, isNot(guest('Lê An', 'Chị').key));
      expect(a.key, isNot(relative.key));
    },
  );
  testWidgets('history shows the two visit types and the original due date', (
    tester,
  ) async {
    late BreathCareDatabase db;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - 10);
    final due = DateTime(start.year, start.month, start.day + 15);
    await tester.runAsync(() async {
      db = await BreathCareDatabase.openInMemory();
      BreathCareDatabase.setTestInstance(db);
      final repo = AssessmentHistoryRepository.instance;
      final base = await repo.saveAssessmentAsync(
        initial(65, {}),
        person: owner,
        timestamp: start.millisecondsSinceEpoch,
      );
      await repo.saveAssessmentAsync(
        follow({}, previous: base),
        person: owner,
        timestamp: now.millisecondsSinceEpoch,
      );
    });
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareHistoryScreen(
              onSelectAssessment: (_) async {},
              onStartNewAssessment: () {},
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đánh giá đầy đủ'), findsOneWidget);
      expect(find.text('Theo dõi'), findsOneWidget);
      expect(
        find.textContaining(
          'Đánh giá đầy đủ tiếp theo vào ${due.day}/${due.month}/${due.year}',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
      BreathCareDatabase.resetSingleton();
    }
  });
  for (final (form, scale) in [(full, 1.2), (repeat, 1.2), (full, 2.0)]) {
    testWidgets(
      'summary has ${form.length} numbered squares on a compact phone at $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: BreathCareQuizScreen(
                questions: form,
                onBack: () {},
                onCompleteQuiz: (_) {},
                assessedPersonLabel: 'An · Chính chủ',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('quiz_header_summary')));
        await tester.pumpAndSettle();
        for (int i = 1; i <= form.length; i++) {
          final tile = find.byKey(ValueKey('quiz_summary_q_$i'));
          expect(
            find.descendant(of: tile, matching: find.text('$i')),
            findsOneWidget,
          );
          final size = tester.getSize(tile);
          expect(size.width, closeTo(size.height, .01));
          expect(size.width, greaterThanOrEqualTo(48));
        }
        final last = find.byKey(ValueKey('quiz_summary_q_${form.length}'));
        await tester.ensureVisible(last);
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(
          find.text('Câu hỏi ${form.length} / ${form.length}'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Next skips complete answers, wraps to missing details and returns to the grid',
    (tester) async {
      final form = full.take(5).toList();
      Map<String, Set<String>>? submitted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareQuizScreen(
              questions: form,
              onBack: () {},
              onCompleteQuiz: (value) => submitted = value,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> key(String id) => tap(find.byKey(ValueKey(id)));
      Future<void> answer(int n) =>
          tap(find.text(form[n - 1].luachon.first.noidung));
      await answer(1);
      await key('quiz_next_btn');
      await tap(find.text('Khác, ghi rõ')); // 2 is missing its required detail.
      await key('quiz_next_btn');
      await answer(3);
      await key('quiz_next_btn');
      await key('quiz_next_btn'); // skip 4
      await answer(5);
      await key('quiz_header_summary');
      expect(find.text('Còn 2 câu chưa hoàn tất'), findsOneWidget);
      expect(find.text('Trả lời câu 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('quiz_submit_btn')), findsNothing);
      await key(
        'quiz_summary_q_5',
      ); // reviewing a complete answer must preserve it
      await key('quiz_next_btn');
      expect(find.text('Câu hỏi 2 / 5'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('BC_Q2_other')),
        'Thông tin bổ sung',
      );
      await tester.pumpAndSettle();
      await key('quiz_next_btn');
      expect(find.text('Câu hỏi 4 / 5'), findsOneWidget);
      await answer(4);
      await tap(find.text('Xem bảng tổng hợp'));
      expect(find.text('Đã trả lời đủ 5/5 câu'), findsOneWidget);
      await key('quiz_summary_q_3');
      await tap(find.text('Xem bảng tổng hợp'));
      await key('quiz_submit_btn');
      expect(submitted, hasLength(5));
      expect(submitted!['BC_Q2'], {'other'});
      expect(tester.takeException(), isNull);
    },
  );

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
    expect(find.text('BẢNG CÂU HỎI'), findsOneWidget);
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
  test('fixed form sizes and explicit non-applicable brush choices', () {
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
    expect(skipped.map((q) => q.id), full.map((q) => q.id));
    for (final question in skipped.skip(7).take(3)) {
      expect(question.luachon.single.id, 'notApplicable');
      expect(question.isComplete({'notApplicable'}, null), isTrue);
    }
    final followUp = WeightedQuestionnaire.visible(repeat, {
      'BC_R9': {'none'},
    });
    expect(followUp.map((q) => q.id), repeat.map((q) => q.id));
    expect(followUp[9].luachon.single.id, 'notApplicable');
    expect(repeat[9].isComplete({'notApplicable'}, null), isFalse);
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
      expect(follow({7: 'lesion'}).nextRecheckDays, 15);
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
    'changing brush answer invalidates old choice and submits 13 answers',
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
      expect(find.text('BẢNG CÂU HỎI'), findsOneWidget);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('quiz_header_q_10')));
      await tap(find.text(repeat[9].luachon.first.noidung));
      await tap(find.byKey(const ValueKey('quiz_header_q_1')));
      for (final q in repeat) {
        if (q.id == 'BC_R10') {
          expect(find.text('Đã chọn (9)'), findsOneWidget);
        }
        await tap(
          find.text(
            q.id == 'BC_R9'
                ? 'Không sử dụng bàn chải'
                : q.id == 'BC_R10'
                ? 'Không áp dụng vì không dùng bàn chải'
                : q.luachon.first.noidung,
          ),
        );
        await tap(
          find.text(q == repeat.last ? 'Xem bảng tổng hợp' : 'Câu tiếp theo'),
        );
      }
      await tap(find.byKey(const ValueKey('quiz_submit_btn')));
      expect(result, hasLength(13));
      expect(result!['BC_R10'], {'notApplicable'});
      expect(tester.takeException(), isNull);
    },
  );
}
