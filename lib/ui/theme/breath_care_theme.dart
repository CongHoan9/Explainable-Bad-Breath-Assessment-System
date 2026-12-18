import 'package:material_ui/material_ui.dart';

/// Bảng màu giao diện BreathCare.
class BreathCareColors {
  const BreathCareColors._();

  static const Color primary = Color(0xFF03428E);
  static const Color primaryDark = Color(0xFF02346F);
  static const Color primaryContainer = Color(0xFFC2EFFF);
  static const Color primaryTint = Color(0xFFEAF8FE);
  static const Color onPrimary = Color(0xFFFFFFFF);

  static const Color accent = Color(0xFFF26522);
  static const Color accentTint = Color(0xFFFFF1E9);
  static const Color accentDark = Color(0xFF9C3D12);
  static const Color onAccent = Color(0xFF182638);

  static const Color background = Color(0xFFF4FAFD);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEDF6FB);

  static const Color border = Color(0xFFDCE9F3);
  static const Color borderStrong = Color(0xFFB9D0E4);

  static const Color textPrimary = Color(0xFF182638);
  static const Color textSecondary = Color(0xFF495E76);
  static const Color textMuted = Color(0xFF566A80);

  // Trạng thái mức độ hôi miệng (Clinical Severity Levels)
  static const Color level0 = Color(0xFF2E7D32); // Không hôi
  static const Color level1 = Color(0xFF689F38); // Hôi 1 (Nhẹ)
  static const Color level2 = Color(0xFFF57C00); // Hôi 2 (Trung bình)
  static const Color level3 = Color(0xFFD32F2F); // Hôi 3 (Nặng / Cần khám)

  static const List<Color> levelLut = <Color>[level0, level1, level2, level3];

  // Báo động & Cảnh báo y khoa
  static const Color alertBg = Color(0xFFFDF2E9);
  static const Color alertBorder = Color(0xFFFADBD8);
  static const Color alertText = Color(0xFFC0392B);

  // Layout constants (Fluid Layout & Flexible Box Model)
  static const double maxContentWidth = 560.0;
}

/// Dùng chung bảng màu và kiểu hiển thị cho các màn hình.
class BreathCareTheme {
  const BreathCareTheme._();

  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: BreathCareColors.primary,
      primary: BreathCareColors.primary,
      onPrimary: BreathCareColors.onPrimary,
      primaryContainer: BreathCareColors.primaryContainer,
      onPrimaryContainer: BreathCareColors.primaryDark,
      secondary: BreathCareColors.accent,
      onSecondary: BreathCareColors.onAccent,
      secondaryContainer: BreathCareColors.accentTint,
      onSecondaryContainer: BreathCareColors.accentDark,
      tertiary: BreathCareColors.primaryContainer,
      onTertiary: BreathCareColors.primaryDark,
      surface: BreathCareColors.surface,
      onSurface: BreathCareColors.textPrimary,
      onSurfaceVariant: BreathCareColors.textSecondary,
      surfaceContainerLow: BreathCareColors.background,
      surfaceContainer: BreathCareColors.surfaceVariant,
      surfaceContainerHigh: BreathCareColors.primaryTint,
      surfaceContainerHighest: BreathCareColors.primaryContainer,
      outlineVariant: BreathCareColors.border,
      error: BreathCareColors.alertText,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: BreathCareColors.background,
      dividerColor: BreathCareColors.border,
      fontFamily: 'Roboto',
      badgeTheme: const BadgeThemeData(
        backgroundColor: BreathCareColors.accent,
        textColor: BreathCareColors.onAccent,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: BreathCareColors.surface,
        foregroundColor: BreathCareColors.textPrimary,
        elevation: 0,
      ),
    );
  }
}
