import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database/co_so_du_lieu.dart';
import 'data/database/kho_lich_cham_soc.dart';
import 'data/dich_vu_thong_bao.dart';
import 'data/kho_tai_khoan.dart';
import 'data/bo_nho_anh_tam.dart';
import 'data/dia_chi_viet_nam.dart';
import 'engine/giao_dien_bo_phan_tich.dart';
import 'l10n/ngon_ngu.dart';
import 'model/ngay_sinh.dart';
import 'engine/vision/danh_gia_anh_sau_chup_onnx.dart';
import 'ui/dieu_huong_ung_dung.dart';
import 'ui/cai_dat_ung_dung.dart';
import 'ui/man_hinh_dang_nhap.dart';
import 'ui/man_hinh_dang_ky.dart';
import 'ui/man_hinh_chao.dart';
import 'ui/theme/giao_dien_chung.dart';

/// Dọn ảnh chọn dở và đăng ký bộ phân tích lưỡi trước khi mở ứng dụng.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await discardInterruptedPhotoSelection();
  AIModelRegistry.registerTongueAnalyzer(OnnxTongueAnalyzer());
  unawaited(VietnamAddresses.prefetch());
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
          ageGroup: BirthDate.group(seed.age),
          birthDate: seed.birthDate,
          gender: seed.gender,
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

class _BreathCareAppState extends State<BreathCareApp>
    with WidgetsBindingObserver {
  static const _preferences = FlutterSecureStorage();
  static const _textSizeKey = 'breathcare.text_size';
  static const _languageKey = 'breathcare.language';
  AppLanguage _language = AppLanguage.system;
  bool _chooseLanguage = false;
  Future<void> _savingLanguage = Future.value();
  static const _onboardingKey = 'breathcare.onboarding_completed.v1';

  LocalAccount? _account;
  GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  Timer? _expiry;
  final Stopwatch _activeTime = Stopwatch();
  Duration _initialRemaining = Duration.zero;
  bool _expired = false;
  bool _closing = false;
  bool _closeFailed = false;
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
    WidgetsBinding.instance.addObserver(this);
    _restoreSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final account = _account;
    if (state == AppLifecycleState.resumed && account != null && !_closing) {
      unawaited(_checkSession(account));
    }
  }

  Future<void> _checkSession(LocalAccount account) async {
    final repository = widget.accountRepository;
    if (repository.remaining(account) == Duration.zero) {
      await _expireSession();
      return;
    }
    try {
      final saved = await repository.restoreSession();
      if (!mounted || _account != account || _closing) return;
      if (saved == null ||
          saved.storageId != account.storageId ||
          saved.sessionCreatedAt != account.sessionCreatedAt) {
        await _expireSession();
      } else {
        _scheduleExpiry(account);
      }
    } catch (_) {
      if (mounted && _account == account) await _expireSession();
    }
  }

  // Tính lại sau khi thiết bị ngủ. Lùi đồng hồ không được kéo dài hẹn giờ.
  bool _scheduleExpiry(LocalAccount account) {
    final byClock = widget.accountRepository.remaining(account);
    final byTimer = _initialRemaining - _activeTime.elapsed;
    final left = byClock < byTimer ? byClock : byTimer;
    if (left <= Duration.zero) {
      unawaited(_expireSession());
      return false;
    }
    _expiry?.cancel();
    _expiry = Timer(left, _expireSession);
    return true;
  }

  void _activate(LocalAccount account) {
    _initialRemaining = widget.accountRepository.remaining(account);
    _activeTime
      ..reset()
      ..start();
    if (!_scheduleExpiry(account)) return;
    setState(() {
      _account = account;
      _expired = false;
      _chooseLanguage = false;
      _showOnboarding = false;
      _showAuthWelcome = false;
    });
  }

  Future<void> _expireSession() => _endSession(expired: true);
  Future<void> _signOut() => _endSession(expired: false);

  Future<void> _endSession({required bool expired}) async {
    if (!mounted || _closing) return;
    _closing = true;
    _expiry?.cancel();
    _activeTime.stop();
    // Hủy cả các route con và hộp thoại trước khi chờ I/O.
    setState(() {
      _navigator = GlobalKey<NavigatorState>();
      _account = null;
      _expired = expired;
      _closeFailed = false;
      _restoring = true;
    });
    try {
      await Future.wait([
        widget.accountRepository.signOut(),
        widget.openWorkspace(null),
      ]);
    } catch (_) {
      if (mounted) setState(() => _closeFailed = true);
    } finally {
      _closing = false;
      if (mounted) setState(() => _restoring = false);
    }
  }

  // Khôi phục phiên trước khi chọn màn hình đầu tiên.
  Future<void> _restoreSession() async {
    setState(() {
      _restoring = true;
      _restoreFailed = false;
    });
    try {
      final session = await widget.accountRepository.readSession();
      final account = session.account;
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
          _expired = session.expired;
          _textSize = textSize;
          _language = language ?? AppLanguage.system;
          _chooseLanguage =
              language == null && account == null && onboardingStatus == null;
          _showOnboarding = account == null && onboardingStatus == null;
          _showAuthWelcome = account == null && onboardingStatus == 'auth';
        });
        if (account != null) _activate(account);
      }
    } catch (_) {
      if (mounted) setState(() => _restoreFailed = true);
    } finally {
      if (mounted && !_closing) setState(() => _restoring = false);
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
    var switchToSignIn = false;
    final account = await Navigator.of(context).push<LocalAccount>(
      MaterialPageRoute(
        builder: (_) => BreathCareRegistrationScreen(
          repository: widget.accountRepository,
          onSignIn: () => switchToSignIn = true,
        ),
      ),
    );
    if (!context.mounted) return;
    if (switchToSignIn) {
      if (await _signIn(context)) await _leaveAuthWelcome();
      return;
    }
    if (account == null) return;
    await _openSignedInAccount(account);
    await _leaveAuthWelcome();
  }

  Future<bool> _openSignedInAccount(LocalAccount account) async {
    try {
      await widget.openWorkspace(account);
      await widget.accountRepository.completeProfileSetup(account);
      if (!mounted) return false;
      _activate(account);
      return _account == account;
    } catch (_) {
      if (mounted) setState(() => _restoreFailed = true);
      return false;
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
            final opened = await _openSignedInAccount(account);
            if (routeContext.mounted) {
              Navigator.of(routeContext).pop(opened ? account : null);
            }
          },
        ),
      ),
    );
    return mounted && account != null && _account == account;
  }

  @override
  Widget build(BuildContext context) {
    return LanguageScope(
      value: _language,
      onChanged: _changeLanguage,
      child: MaterialApp(
        navigatorKey: _navigator,
        locale: _language.locale,
        supportedLocales: AppLanguage.supportedLocales,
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
    if (_closeFailed) {
      return BreathCareSplashScreen(
        onRetry: () => _endSession(expired: _expired),
      );
    }
    if (_restoreFailed) {
      return BreathCareSplashScreen(onRetry: _restoreSession);
    }
    if (_expired) {
      return BreathCareSignInScreen(
        repository: widget.accountRepository,
        sessionExpired: true,
        onAuthenticated: (account) async {
          await _openSignedInAccount(account);
          await _saveOnboardingStatus();
        },
      );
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
