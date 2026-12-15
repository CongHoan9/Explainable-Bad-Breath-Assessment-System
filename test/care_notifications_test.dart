import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/care_notification_service.dart';
import 'package:mobileapp/data/database/breath_care_database.dart';
import 'package:mobileapp/data/database/breath_care_schema.dart';
import 'package:mobileapp/data/database/care_schedule_repository.dart';
import 'package:mobileapp/data/database/care_tracking_models.dart';
import 'package:mobileapp/ui/breath_care_care_calendar.dart';
import 'package:mobileapp/data/history/assessment_history_repository.dart';
import 'package:mobileapp/data/questionnaire_repository.dart';
import 'package:mobileapp/ui/breath_care_notifications_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.mobileapp/care_notifications');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'Reminder sync includes disabled state, repeat days and date anchor',
    () async {
      MethodCall? received;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            received = call;
            return null;
          });
      await CareNotificationService.sync([
        const CareReminder(
          id: 'water',
          profileId: 'self',
          type: CareReminderType.hydration,
          title: 'Uống nước',
          description: 'Một cốc nước',
          hour: 14,
          minute: 30,
          daysOfWeek: [1, 3, 5],
          intervalDays: 3,
          nextTriggerAt: 123456,
          isEnabled: false,
          createdAt: 0,
          updatedAt: 0,
        ),
      ]);
      expect(received!.method, 'sync');
      final reminder = (received!.arguments['reminders'] as List).single as Map;
      expect(reminder['enabled'], false);
      expect(reminder['daysOfWeek'], [1, 3, 5]);
      expect(reminder['intervalDays'], 3);
      expect(reminder['nextTriggerAt'], 123456);
      expect(reminder['hour'], 14);
      expect(reminder['minute'], 30);
    },
  );

  test('Unread badge counts delivered unread messages', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => {
            'enabled': true,
            'items': [
              {'read': false},
              {'read': true},
              {'read': false},
            ],
          },
        );
    expect((await CareNotificationService.state()).unreadCount, 2);
  });

  test(
    'Preferences forward an empty selection and filter legacy reminders',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'setPreferences') {
              expect(call.arguments, {
                'accountId': 'account-id',
                'showNotifications': true,
                'vibrate': true,
                'categories': [],
              });
              return true;
            }
            return {
              'enabled': true,
              'items': [
                {'id': 'reminder', 'read': false},
                {'id': 'notice', 'read': false, 'category': 'notices'},
              ],
              'preferences': {
                'showNotifications': true,
                'vibrate': true,
                'categories': ['notices'],
              },
            };
          });
      expect(
        await CareNotificationService.setPreferences(
          'account-id',
          const CareNotificationPreferences(vibrate: true, categories: {}),
        ),
        isTrue,
      );
      final state = await CareNotificationService.state();
      expect(state.preferences.vibrate, isTrue);
      expect(state.items, hasLength(2));
      expect(state.visibleItems.single['id'], 'notice');
      expect(state.unreadCount, 1);
      expect(
        CareNotificationPreferences.fromPlatform({'categories': []}).categories,
        isEmpty,
      );
      expect(
        CareNotificationState(
          items: state.items,
          preferences: state.preferences.copyWith(showNotifications: false),
        ).unreadCount,
        0,
      );
    },
  );

  testWidgets('Inbox swipes between categories and applies preferences', (
    tester,
  ) async {
    final preferences = ValueNotifier(const CareNotificationPreferences());
    addTearDown(preferences.dispose);
    AssessmentHistoryRepository.clearAll();
    addTearDown(AssessmentHistoryRepository.clearAll);
    AssessmentHistoryRepository.save(
      QuestionnaireRepository.createSampleResult(level: 2)
          .copyWith(id: 'inbox-test-result', severityTitle: 'Kết quả đã lưu'),
    );
    String? openedResult;
    var section = NotificationSection.all;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: preferences,
            builder: (context, selected, _) => StatefulBuilder(
              builder: (context, setState) => BreathCareNotificationsScreen(
                section: section,
                onSectionChanged: (value) => setState(() => section = value),
                notificationState: CareNotificationState(
                  preferences: selected,
                  items: const [
                    {
                      'title': 'Nhắc uống nước',
                      'receivedAt': 1000,
                      'read': false,
                    },
                    {
                      'title': 'Tin từ ứng dụng',
                      'receivedAt': 2000,
                      'category': 'notices',
                    },
                  ],
                ),
                onOpenResult: (item) => openedResult = item.id,
                onManageReminders: () {},
                onOpenCalendar: () {},
                onOpenConsultation: (_) {},
                onShowVisitGuidance: () {},
                onOpenAbout: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kết quả đã lưu'), findsOneWidget);
    expect(find.text('Nhắc uống nước'), findsOneWidget);
    final pages = find.byType(TabBarView);
    final swipe = Offset(tester.getSize(pages).width * 0.65, 0);
    await tester.drag(pages, -swipe);
    await tester.pumpAndSettle();
    expect(section, NotificationSection.results);
    expect(find.text('Nhắc uống nước'), findsNothing);
    await tester.tap(find.text('Kết quả đã lưu'));
    expect(openedResult, 'inbox-test-result');
    await tester.drag(pages, -swipe);
    await tester.pumpAndSettle();
    expect(section, NotificationSection.reminders);
    expect(find.text('Kết quả đã lưu'), findsNothing);
    expect(find.text('Nhắc uống nước'), findsOneWidget);
    await tester.drag(pages, -swipe);
    await tester.pumpAndSettle();
    expect(section, NotificationSection.notices);
    expect(find.text('Tin từ ứng dụng'), findsOneWidget);
    expect(find.text('Nhắc uống nước'), findsNothing);
    await tester.drag(pages, swipe);
    await tester.pumpAndSettle();
    expect(section, NotificationSection.reminders);
    preferences.value = const CareNotificationPreferences(
      categories: {CareNotificationCategory.notices},
    );
    await tester.pumpAndSettle();
    expect(find.text('Nhắc uống nước'), findsNothing);
    expect(find.text('Lịch nhắc chăm sóc'), findsOneWidget);
    final all = find.widgetWithText(Tab, 'Tất cả');
    await tester.ensureVisible(all);
    await tester.pumpAndSettle();
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(find.text('Kết quả đã lưu'), findsNothing);
    expect(find.text('Tin từ ứng dụng'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'A delivered appointment notification marks its day and its entry',
    (tester) async {
      final now = DateTime.now();
      final scheduled = DateTime(
        now.year,
        now.month,
        now.day,
        now.hour,
        now.minute,
      );
      final when = scheduled.millisecondsSinceEpoch;
      late BreathCareDatabase database;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        return call.method == 'state'
            ? {
                'enabled': true,
                'items': [
                  {
                    'id': 'calendar-event:$when',
                    'receivedAt': when,
                    'read': false,
                  },
                ],
              }
            : null;
      });
      await tester.runAsync(() async {
        database = await BreathCareDatabase.openInMemory();
        BreathCareDatabase.setTestInstance(database);
        await CareScheduleRepository.withDatabase(database).upsertReminder(
          CareReminder(
            id: 'calendar-event',
            profileId: BreathCareSchema.defaultProfileId,
            type: CareReminderType.custom,
            title: 'Lịch tư vấn thử',
            description: '',
            hour: scheduled.hour,
            minute: scheduled.minute,
            intervalDays: 0,
            nextTriggerAt: when,
            createdAt: when,
            updatedAt: when,
          ),
        );
      });
      addTearDown(() async {
        await database.close();
        BreathCareDatabase.resetSingleton();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareCareCalendar(
              unreadNotifications: 1,
              onOpenRecurringReminders: () {},
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(
          find.bySemanticsLabel(RegExp('1 mốc, có thông báo mới')),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
      expect(find.text('Lịch tư vấn thử'), findsOneWidget);
      expect(find.textContaining('Thông báo mới'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
