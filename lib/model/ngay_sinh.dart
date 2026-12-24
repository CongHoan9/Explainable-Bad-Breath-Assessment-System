/// Ngày sinh là ngày trên lịch, không chuyển múi giờ.
abstract final class BirthDate {
  static DateTime? parse(String iso) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(iso)) return null;
    final date = DateTime.tryParse(iso);
    return date != null && format(date) == iso ? date : null;
  }

  static String format(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String display(String iso) =>
      parse(iso) == null ? '' : iso.split('-').reversed.join('/');

  static String fromInput(String text) => text.split('/').reversed.join('-');

  static int? age(String iso, {DateTime? today}) {
    final birth = parse(iso);
    if (birth == null) return null;
    final now = today ?? DateTime.now();
    final before =
        now.month < birth.month ||
        (now.month == birth.month && now.day < birth.day);
    return now.year - birth.year - (before ? 1 : 0);
  }

  static bool valid(String iso, {DateTime? today}) {
    final years = age(iso, today: today);
    return years != null && years >= 1 && years <= 120;
  }

  static String group(int years) => switch (years) {
    < 18 => 'under18',
    < 35 => '18-34',
    < 55 => '35-54',
    _ => '55+',
  };
}
