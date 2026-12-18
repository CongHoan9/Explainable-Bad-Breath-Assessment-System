import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database/breath_care_database.dart';
import 'data/database/care_schedule_repository.dart';
import 'data/care_notification_service.dart';
import 'data/local_account_repository.dart';
import 'data/picked_photo_cache.dart';
import 'engine/ai_interfaces.dart';
import 'l10n/language.dart';
import 'engine/vision/onnx_tongue_post_capture_evaluator.dart';
import 'ui/breath_care_app_navigation.dart';
import 'ui/breath_care_settings_screen.dart';
import 'ui/breath_care_sign_in_screen.dart';
import 'ui/breath_care_registration_screen.dart';
import 'ui/breath_care_welcome_screens.dart';
import 'ui/theme/breath_care_theme.dart';

/// Dọn ảnh chọn dở và đăng ký bộ phân tích lưỡi trước khi mở ứng dụng.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await discardInterruptedPhotoSelection();
  AIModelRegistry.registerTongueAnalyzer(OnnxTongueAnalyzer());
  runApp(const BreathCareApp());
}

/// Chuyển cơ sở dữ liệu và lịch nhắc theo tài khoản đang dùng.
Future<void> _openAccountWorkspace(LocalAccount? account) async {
  if (account == null) {
    await CareNotificationService.selectAccount(null);
    await BreathCareDatabase.selectAccount(null);
    return;
  }
  try {
    await BreathCareDatabase.selectAccount(
      account.storageId,
      usesLegacyData: account.usesLegacyData,
    );
    await CareNotificationService.selectAccount(
      account.storageId,
      usesLegacyData: account.usesLegacyData,
    );
    await CareScheduleRepository.instance.initialize();
    // Chỉ điền thông tin đăng ký khi hồ sơ còn chờ khởi tạo.
    final seed = account.pendingProfile;
    if (seed != null) {
      final repository = CareScheduleRepository.instance;
      final profile = repository.cachedProfile!;
      await repository.updateProfile(
        profile.copyWith(
          displayName: account.name,
          age: seed.age,
          ageGroup: switch (seed.age) {
            < 18 => 'under18',
            < 35 => '18-34',
            < 55 => '35-54',
            _ => '55+',
          },
          occupation: seed.occupation,
          address: seed.address,
          phone: account.phone,
          contactEmail: account.email,
        ),
      );
    }
  } catch (_) {
    await CareNotificationService.selectAccount(null);
    rethrow;
  }
}

class BreathCareApp extends StatefulWidget {
  const BreathCareApp({
    super.key,
    this.accountRepository = const LocalAccountRepository(),
    this.openWorkspace = _openAccountWorkspace,
  });

  final LocalAccountRepository accountRepository;
  final Future<void> Function(LocalAccount?) openWorkspace;

  @override
  State<BreathCareApp> createState() => _BreathCareAppState();
}

class _BreathCareAppState extends State<BreathCareApp> {
  static const _preferences = FlutterSecureStorage();
  static const _textSizeKey = 'breathcare.text_size';
  static const _languageKey = 'breathcare.language';
  AppLanguage _language = AppLanguage.system;
  bool _chooseLanguage = false;
  Future<void> _savingLanguage = Future.value();
  static const _onboardingKey = 'breathcare.onboarding_completed.v1';

  LocalAccount? _account;
  double _textSize = BreathCareTextSize.defaultValue;
  Future<void> _pendingTextSizeWrite = Future<void>.value();
  bool _restoring = true;
  bool _restoreFailed = false;
  bool _showOnboarding = false;
  bool _showAuthWelcome = false;
  bool _finishingOnboarding = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  // Khôi phục phiên trước khi chọn màn hình đầu tiên.
  Future<void> _restoreSession() async {
    setState(() {
      _restoring = true;
      _restoreFailed = false;
    });
    try {
      final account = await widget.accountRepository.restoreSession();
      final textSize = await _restoreTextSize();
      final language = await _restoreLanguage();
      // Đồng bộ Android độc lập để không chặn khôi phục phiên đăng nhập.
      unawaited(
        CareNotificationService.setLanguage(language ?? AppLanguage.system),
      );
      final onboardingStatus = await _readOnboardingStatus();
      await widget.openWorkspace(account);
      if (account != null) {
        await widget.accountRepository.completeProfileSetup(account);
        if (onboardingStatus != '1') await _saveOnboardingStatus();
      }
      if (mounted) {
        setState(() {
          _account = account;
          _textSize = textSize;
          _language = language ?? AppLanguage.system;
          _chooseLanguage =
              language == null && account == null && onboardingStatus == null;
          _showOnboarding = account == null && onboardingStatus == null;
          _showAuthWelcome = account == null && onboardingStatus == 'auth';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _restoreFailed = true);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  // null là lần đầu mở, 'auth' là đang ở trang chào, '1' là đã xem xong.
  Future<String?> _readOnboardingStatus() async {
    try {
      final value = await _preferences.read(key: _onboardingKey);
      return value == '1' || value == 'auth' ? value : null;
    } on Exception {
      return null;
    }
  }

  Future<void> _saveOnboardingStatus([String value = '1']) async {
    try {
      await _preferences.write(key: _onboardingKey, value: value);
    } on Exception catch (error) {
      debugPrint('BreathCare onboarding status could not be saved: $error');
    }
  }

  Future<void> _finishOnboarding() async {
    if (_finishingOnboarding) return;
    setState(() => _finishingOnboarding = true);
    await _saveOnboardingStatus('auth');
    if (!mounted) return;
    setState(() {
      _showOnboarding = false;
      _showAuthWelcome = true;
      _finishingOnboarding = false;
    });
  }

  Future<void> _leaveAuthWelcome() async {
    await _saveOnboardingStatus();
    if (mounted) setState(() => _showAuthWelcome = false);
  }

  // Mở dữ liệu của tài khoản mới trước khi rời màn hình chào.
  Future<void> _register(BuildContext context) async {
    final account = await Navigator.of(context).push<LocalAccount>(
      MaterialPageRoute(
        builder: (_) =>
            BreathCareRegistrationScreen(repository: widget.accountRepository),
      ),
    );
    if (!mounted || account == null) return;
    try {
      await widget.openWorkspace(account);
      await widget.accountRepository.completeProfileSetup(account);
      if (!mounted) return;
      setState(() => _account = account);
      await _leaveAuthWelcome();
    } catch (_) {
      if (mounted) setState(() => _restoreFailed = true);
    }
  }

  Future<AppLanguage?> _restoreLanguage() async {
    try {
      final value = await _preferences.read(key: _languageKey);
      return AppLanguage.values.where((item) => item.name == value).firstOrNull;
    } on Exception {
      return null;
    }
  }

  void _changeLanguage(AppLanguage language) {
    setState(() {
      _language = language;
      _chooseLanguage = false;
    });
    unawaited(CareNotificationService.setLanguage(language));
    _savingLanguage = _savingLanguage.then((_) async {
      try {
        await _preferences.write(key: _languageKey, value: language.name);
      } on Exception catch (error) {
        debugPrint('Could not save language: $error');
      }
    });
  }

  Future<double> _restoreTextSize() async {
    try {
      final saved = await _preferences.read(key: _textSizeKey);
      return BreathCareTextSize.fromStoredValue(saved);
    } on Exception {
      return BreathCareTextSize.defaultValue;
    }
  }

  void _updateTextSize(double value) {
    final size = BreathCareTextSize.normalize(value);
    if (size == _textSize) return;
    setState(() => _textSize = size);
    // Ghi tuần tự để thao tác kéo nhanh không làm lưu nhầm cỡ chữ cũ.
    _pendingTextSizeWrite = _pendingTextSizeWrite.then((_) async {
      try {
        await _preferences.write(
          key: _textSizeKey,
          value: size.toStringAsFixed(1),
        );
      } on Exception catch (error) {
        debugPrint('BreathCare text size could not be saved: $error');
      }
    });
  }

  // Trả về true để tiếp tục thao tác đang chờ đăng nhập.
  Future<bool> _signIn(BuildContext context) async {
    final account = await Navigator.of(context).push<LocalAccount>(
      MaterialPageRoute(
        builder: (routeContext) => BreathCareSignInScreen(
          repository: widget.accountRepository,
          onAuthenticated: (account) async {
            try {
              await widget.openWorkspace(account);
              await widget.accountRepository.completeProfileSetup(account);
            } catch (_) {
              if (mounted) {
                setState(() {
                  _account = null;
                  _restoreFailed = true;
                });
              }
              if (routeContext.mounted) Navigator.of(routeContext).pop();
              return;
            }
            if (routeContext.mounted) Navigator.of(routeContext).pop(account);
          },
        ),
      ),
    );
    if (!mounted || account == null) return false;
    setState(() => _account = account);
    return true;
  }

  // Đóng phiên và ngắt lịch nhắc của tài khoản vừa đăng xuất.
  Future<void> _signOut() async {
    await widget.accountRepository.signOut();
    try {
      await widget.openWorkspace(null);
      if (mounted) setState(() => _account = null);
    } catch (_) {
      if (mounted) {
        setState(() {
          _account = null;
          _restoreFailed = true;
        });
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LanguageScope(
      value: _language,
      onChanged: _changeLanguage,
      child: MaterialApp(
        locale: _language.locale,
        supportedLocales: const [Locale('vi'), Locale('en')],
        localeListResolutionCallback: resolveLanguage,
        localizationsDelegates: const [
          AppStrings.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        title: 'BreathCare AI',
        debugShowCheckedModeBanner: false,
        theme: BreathCareTheme.lightTheme,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: _BreathCareTextScaler(media.textScaler, _textSize),
            ),
            child: child!,
          );
        },
        home: _buildHome(),
      ),
    );
  }

  // Ưu tiên trạng thái tải và lỗi trước khi hiện giới thiệu hoặc trang chủ.
  Widget _buildHome() {
    if (_restoring) {
      return const BreathCareSplashScreen();
    }
    if (_restoreFailed) {
      return BreathCareSplashScreen(onRetry: _restoreSession);
    }
    if (_chooseLanguage) return const LanguageWelcome();
    if (_showOnboarding) {
      return Builder(
        builder: (context) => BreathCareOnboardingScreen(
          finishing: _finishingOnboarding,
          onFinish: _finishOnboarding,
        ),
      );
    }

    if (_showAuthWelcome) {
      return Builder(
        builder: (context) => BreathCareAuthWelcomeScreen(
          onRegister: () => _register(context),
          onSignIn: () async {
            if (await _signIn(context)) await _leaveAuthWelcome();
          },
          onExplore: _leaveAuthWelcome,
        ),
      );
    }

    return BreathCareAppNavigation(
      account: _account,
      onSignIn: _signIn,
      onSignOut: _signOut,
      textSize: _textSize,
      onTextSizeChanged: _updateTextSize,
    );
  }
}

// Áp dụng cỡ chữ trong ứng dụng sau cỡ chữ của hệ thống.
class _BreathCareTextScaler extends TextScaler {
  const _BreathCareTextScaler(this.systemScaler, this.multiplier);

  final TextScaler systemScaler;
  final double multiplier;

  @override
  double scale(double fontSize) => systemScaler.scale(fontSize) * multiplier;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _BreathCareTextScaler &&
      other.systemScaler == systemScaler &&
      other.multiplier == multiplier;

  @override
  int get hashCode => Object.hash(systemScaler, multiplier);
}
