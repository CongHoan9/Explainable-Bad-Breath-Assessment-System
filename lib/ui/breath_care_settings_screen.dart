import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/care_notification_service.dart';
import 'theme/breath_care_theme.dart';

/// Chuẩn hóa cỡ chữ theo bước 0,1 và đọc lại lựa chọn từ bản cũ.
class BreathCareTextSize {
  const BreathCareTextSize._();

  static const minimum = 1.0;
  static const maximum = 2.0;
  static const defaultValue = 1.2;

  static double normalize(double value) => value.isFinite
      ? (value.clamp(minimum, maximum) * 10).round() / 10
      : defaultValue;

  static double fromStoredValue(String? saved) {
    final value = switch (saved) {
      'standard' => 1.0,
      'large' => 1.5,
      'extraLarge' => 2.0,
      _ => double.tryParse(saved ?? ''),
    };
    return value == null ? defaultValue : normalize(value);
  }

  static String label(double value) =>
      '${value.toStringAsFixed(1).replaceAll('.', ',')}×';
}

class BreathCareSettingsScreen extends StatelessWidget {
  const BreathCareSettingsScreen({
    super.key,
    required this.onPersonal,
    required this.onApplication,
    required this.onNotifications,
    required this.onAbout,
  });

  final VoidCallback onPersonal;
  final VoidCallback onApplication;
  final VoidCallback onNotifications;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    final entries = [
      ('Cài đặt thông tin cá nhân', Icons.person_outline, onPersonal),
      ('Cài đặt ứng dụng', Icons.tune, onApplication),
      ('Cài đặt thông báo', Icons.notifications_outlined, onNotifications),
      ('Về chúng tôi', Icons.info_outline, onAbout),
    ];
    return _SettingsList(
      children: [
        for (final (label, icon, onTap) in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              margin: EdgeInsets.zero,
              color: BreathCareColors.surface,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                leading: Icon(icon, color: BreathCareColors.primary),
                title: Text(
                  context.tr(label),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onTap,
              ),
            ),
          ),
      ],
    );
  }
}

/// Quản lý quyền hệ thống, rung và các nhóm thông báo trong ứng dụng.
class BreathCareNotificationSettingsScreen extends StatefulWidget {
  const BreathCareNotificationSettingsScreen({
    super.key,
    required this.notificationState,
    required this.onSaved,
  });

  final CareNotificationState notificationState;
  final Future<bool> Function(CareNotificationPreferences) onSaved;

  @override
  State<BreathCareNotificationSettingsScreen> createState() =>
      _BreathCareNotificationSettingsScreenState();
}

class _BreathCareNotificationSettingsScreenState
    extends State<BreathCareNotificationSettingsScreen> {
  bool _saving = false;

  Future<void> _save(CareNotificationPreferences preferences) async {
    setState(() => _saving = true);
    final saved = await widget.onSaved(preferences);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Không lưu được cài đặt thông báo.')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.notificationState;
    final preferences = state.preferences;
    final canEditOptions = !_saving && preferences.showNotifications;

    return _SettingsList(
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                title: Text(context.tr('Hiển thị thông báo')),
                value: preferences.showNotifications,
                onChanged: _saving
                    ? null
                    : (value) =>
                          _save(preferences.copyWith(showNotifications: value)),
              ),
              SwitchListTile(
                title: Text(context.tr('Rung khi có thông báo')),
                value: preferences.vibrate,
                onChanged: canEditOptions
                    ? (value) => _save(preferences.copyWith(vibrate: value))
                    : null,
              ),
              ListTile(
                title: Text(context.tr('Quyền thông báo Android')),
                subtitle: Text(
                  context.tr(state.enabled ? 'Đã cho phép' : 'Đang tắt'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: CareNotificationService.requestPermission,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          context.tr('Nhóm thông báo'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final category in CareNotificationCategory.values)
                SwitchListTile(
                  title: Text(context.tr(category.label)),
                  value: preferences.categories.contains(category),
                  onChanged: canEditOptions
                      ? (value) {
                          final categories = {...preferences.categories};
                          if (value) {
                            categories.add(category);
                          } else {
                            categories.remove(category);
                          }
                          _save(preferences.copyWith(categories: categories));
                        }
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class BreathCareTextSizeSettings extends StatelessWidget {
  const BreathCareTextSizeSettings({
    super.key,
    required this.size,
    required this.onChanged,
  });

  final double size;
  final ValueChanged<double> onChanged;
  String _label(BuildContext context, double value) =>
      Localizations.localeOf(context).languageCode == 'en'
      ? '${value.toStringAsFixed(1)}×'
      : BreathCareTextSize.label(value);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const LanguageSetting(),
      Row(
        children: [
          Expanded(
            child: Text(
              context.tr('Cỡ chữ'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Text(
            _label(context, size),
            key: const ValueKey('text-size-value'),
            style: const TextStyle(
              color: BreathCareColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      Semantics(
        label: context.tr('Cỡ chữ'),
        child: Slider(
          key: const ValueKey('text-size-slider'),
          value: size,
          min: BreathCareTextSize.minimum,
          max: BreathCareTextSize.maximum,
          divisions: 10,
          label: _label(context, size),
          semanticFormatterCallback: (value) => _label(context, value),
          onChanged: onChanged,
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(context.tr('1×')), Text(context.tr('2×'))],
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: BreathCareColors.primaryTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(context.tr('Đây là cỡ chữ bạn đang chọn.')),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: size == BreathCareTextSize.defaultValue
              ? null
              : () => onChanged(BreathCareTextSize.defaultValue),
          child: Text(context.tr('Về mặc định (1,2×)')),
        ),
      ),
    ],
  );
}

class BreathCareAboutScreen extends StatelessWidget {
  const BreathCareAboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const version = String.fromEnvironment('FLUTTER_BUILD_NAME');
    return _SettingsList(
      children: [
        Card(
          color: BreathCareColors.surface,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BreathCare AI',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (version.isNotEmpty) Text(context.tr('Phiên bản $version')),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'BreathCare hỗ trợ đánh giá tình trạng hơi thở và theo dõi việc chăm sóc răng miệng.',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'Đơn vị nghiên cứu: Viện Công nghệ Thông tin, Đại học Quốc gia Hà Nội.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(context.tr('Phòng khám chuyên khoa Răng Hàm Mặt')),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsList extends StatelessWidget {
  const _SettingsList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: BreathCareColors.maxContentWidth,
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: children,
      ),
    ),
  );
}
