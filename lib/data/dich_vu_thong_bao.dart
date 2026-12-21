import 'package:flutter/services.dart';

import '../l10n/ngon_ngu.dart';
import 'database/du_lieu_cham_soc.dart';

enum CareNotificationCategory {
  results('Kết quả chẩn đoán'),
  reminders('Quản lý nhắc nhở'),
  notices('Thông báo'),
  support('Tư vấn hỗ trợ'),
  other('Khác');

  const CareNotificationCategory(this.label);
  final String label;

  static CareNotificationCategory ofItem(Map<String, dynamic> item) =>
      switch (item['category']) {
        null || 'reminders' => reminders,
        'results' => results,
        'notices' => notices,
        'support' => support,
        _ => other,
      };
}

class CareNotificationPreferences {
  const CareNotificationPreferences({
    this.showNotifications = true,
    this.vibrate = false,
    this.categories = const {...CareNotificationCategory.values},
  });

  factory CareNotificationPreferences.fromPlatform(Object? value) {
    if (value is! Map) return const CareNotificationPreferences();
    final categories = value['categories'];
    return CareNotificationPreferences(
      showNotifications: value['showNotifications'] != false,
      vibrate: value['vibrate'] == true,
      categories: categories is List
          ? Set.unmodifiable(
              CareNotificationCategory.values.where(
                (category) => categories.contains(category.name),
              ),
            )
          : const {...CareNotificationCategory.values},
    );
  }

  final bool showNotifications;
  final bool vibrate;
  final Set<CareNotificationCategory> categories;

  bool allows(CareNotificationCategory category) =>
      showNotifications && categories.contains(category);

  CareNotificationPreferences copyWith({
    bool? showNotifications,
    bool? vibrate,
    Set<CareNotificationCategory>? categories,
  }) => CareNotificationPreferences(
    showNotifications: showNotifications ?? this.showNotifications,
    vibrate: vibrate ?? this.vibrate,
    categories: categories ?? this.categories,
  );
}

class CareNotificationState {
  const CareNotificationState({
    this.enabled = false,
    this.items = const [],
    this.preferences = const CareNotificationPreferences(),
  });

  final bool enabled;
  final List<Map<String, dynamic>> items;
  final CareNotificationPreferences preferences;

  Iterable<Map<String, dynamic>> get visibleItems => items.where(
    (item) => preferences.allows(CareNotificationCategory.ofItem(item)),
  );

  int get unreadCount =>
      visibleItems.where((item) => item['read'] != true).length;
}

/// Đồng bộ lịch nhắc và trạng thái đã đọc với Android theo tài khoản.
class CareNotificationService {
  static const _channel = MethodChannel(
    'com.example.mobileapp/care_notifications',
  );

  static void watch(void Function()? onReceived) {
    _channel.setMethodCallHandler(
      onReceived == null
          ? null
          : (call) async {
              if (call.method == 'received') onReceived();
            },
    );
  }

  static Future<void> selectAccount(
    String? accountStorageId, {
    bool usesLegacyData = false,
  }) async {
    try {
      await _channel.invokeMethod<void>('selectAccount', {
        'accountId': accountStorageId,
        'usesLegacyData': usesLegacyData,
      });
    } on MissingPluginException {
      // Lịch nhắc cục bộ do phía Android xử lý.
    }
  }

  static Future<void> sync(
    List<CareReminder> reminders, {
    String? accountStorageId,
  }) async {
    // Android có thể phát lời nhắc khi ứng dụng đã đóng.
    final catalogs = <String, AppStrings>{};
    if (reminders.any(
      (r) => r.hasSystemTitle || r.id.startsWith('rem_calendar_'),
    )) {
      for (final locale in AppLanguage.supportedLocales) {
        final code = locale.languageCode;
        if (code == 'vi') continue;
        final suffix = code[0].toUpperCase() + code.substring(1);
        catalogs[suffix] = await AppStrings.forLocale(locale);
      }
    }
    await _invoke('sync', {
      'accountId': ?accountStorageId,
      'reminders': reminders
          .map(
            (reminder) => {
              'id': reminder.id,
              'title': reminder.title,
              'description': reminder.description,
              for (final entry in catalogs.entries) ...{
                if (reminder.hasSystemTitle)
                  'title${entry.key}': entry.value.translate(reminder.title),
                if (reminder.hasSystemTitle ||
                    reminder.id.startsWith('rem_calendar_'))
                  'description${entry.key}': entry.value.translate(
                    reminder.description,
                  ),
              },
              'hour': reminder.hour,
              'minute': reminder.minute,
              'daysOfWeek': reminder.daysOfWeek,
              'intervalDays': reminder.intervalDays,
              'nextTriggerAt': reminder.nextTriggerAt,
              'enabled': reminder.isEnabled,
            },
          )
          .toList(),
    });
  }

  static Future<void> setLanguage(AppLanguage language) async {
    await _invoke('setLanguage', {'language': language.name});
  }

  static Future<CareNotificationState> state() async {
    final value = await _invoke('state');
    if (value is! Map) return const CareNotificationState();
    return CareNotificationState(
      enabled: value['enabled'] == true,
      preferences: CareNotificationPreferences.fromPlatform(
        value['preferences'],
      ),
      items: (value['items'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList(),
    );
  }

  static Future<bool> setPreferences(
    String accountStorageId,
    CareNotificationPreferences preferences,
  ) async =>
      await _invoke('setPreferences', {
        'accountId': accountStorageId,
        'showNotifications': preferences.showNotifications,
        'vibrate': preferences.vibrate,
        'categories': preferences.categories
            .map((category) => category.name)
            .toList(),
      }) ==
      true;

  static Future<void> requestPermission() async {
    await _invoke('requestPermission');
  }

  static Future<void> markRead() async {
    await _invoke('markRead');
  }

  static Future<bool> consumeOpen() async =>
      await _invoke('consumeOpen') == true;

  static Future<Object?> _invoke(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
