import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/database/breath_care_database.dart';
import '../data/care_notification_service.dart';
import 'breath_care_notifications_screen.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/history/assessment_history_repository.dart';
import '../data/history/assessment_history_models.dart';
import '../model/assessment_person.dart';
import '../data/weighted_questionnaire.dart';
import '../engine/weighted_assessment.dart';
import '../data/local_account_repository.dart';
import '../data/user_guide_preferences.dart';
import '../engine/vision/onnx_tongue_post_capture_evaluator.dart';
import '../engine/vision/tongue_portrait.dart';
import '../model/questionnaire_models.dart';
import 'breath_care_camera_screen.dart';
import 'breath_care_account_screen.dart';
import 'breath_care_care_calendar.dart';
import 'breath_care_consultation_screen.dart';
import 'breath_care_identity_settings.dart';
import 'breath_care_person_screen.dart';
import 'breath_care_history_screen.dart';
import 'breath_care_home_screen.dart';
import 'breath_care_profile_screen.dart';
import 'breath_care_quiz_screen.dart';
import 'breath_care_result_screen.dart';
import 'breath_care_settings_screen.dart';
import 'components/screen_entrance.dart';
import 'components/guided_tour_overlay.dart';
import 'theme/breath_care_theme.dart';

/// Các màn hình sau bước giới thiệu và chọn tài khoản.
enum AppScreenState {
  home,
  camera,
  person,
  quiz,
  result,
  history,
  consultation,
  account,
  family,
  careCalendar,
  dailyCare,
  settings,
  personalSettings,
  applicationSettings,
  notificationInbox,
  notificationSettings,
  reminderSettings,
  about,
}

/// Điều hướng và giữ dữ liệu của lượt đánh giá đang thực hiện.
class BreathCareAppNavigation extends StatefulWidget {
  const BreathCareAppNavigation({
    super.key,
    required this.account,
    required this.onSignIn,
    required this.onSignOut,
    this.textSize = BreathCareTextSize.defaultValue,
    this.onTextSizeChanged,
  });

  final LocalAccount? account;
  final Future<bool> Function(BuildContext context) onSignIn;
  final Future<void> Function() onSignOut;
  final double textSize;
  final ValueChanged<double>? onTextSizeChanged;

  @override
  State<BreathCareAppNavigation> createState() =>
      _BreathCareAppNavigationState();
}

class _BreathCareAppNavigationState extends State<BreathCareAppNavigation>
    with WidgetsBindingObserver {
  static const _destinations = [
    (AppScreenState.home, 'Trang chủ', Icons.home_outlined),
    (AppScreenState.camera, 'Chẩn đoán', Icons.document_scanner_outlined),
    (AppScreenState.dailyCare, 'Chăm sóc hàng ngày', Icons.favorite_border),
    (AppScreenState.history, 'Lịch sử chẩn đoán', Icons.history),
    (AppScreenState.settings, 'Cài đặt', Icons.settings_outlined),
  ];

  final _navVisible = ValueNotifier(true);
  double _scrollDistance = 0;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _guideHostKey = GlobalKey();
  final _assessmentGuideKey = GlobalKey();
  final _menuGuideKey = GlobalKey();
  final _navGuideKeys = {
    for (final name in [
      'home',
      'consultation',
      'diagnosis',
      'history',
      'account',
    ])
      name: GlobalKey(),
  };
  static const _guidePreferences = UserGuidePreferences();
  bool _showGuideOffer = false;
  bool _guideActive = false;
  int _guideIndex = 0;
  int _guideLayoutRequest = 0;
  int _guideOfferRequest = 0;
  Rect? _guideRect;
  bool _drawerOpen = false;
  bool _openingSignIn = false;
  bool _signingOut = false;
  AppScreenState _currentScreen = AppScreenState.home;
  FullAssessmentResult? _currentResult;
  RecognizedTongueCapture? _recognizedTongueCapture;
  ConfirmedTongueCapture? _latestTongueCapture;
  bool _isAnalyzingCoating = false;
  String? _retakePhotoReason;
  AppScreenState _resultBackScreen = AppScreenState.home;
  AppScreenState _personalBackScreen = AppScreenState.settings;
  AppScreenState _reminderBackScreen = AppScreenState.notificationInbox;
  AppScreenState _notificationBackScreen = AppScreenState.home;
  AppScreenState _calendarBackScreen = AppScreenState.account;
  AppScreenState _aboutBackScreen = AppScreenState.settings;
  NotificationSection _notificationSection = NotificationSection.all;
  ConsultationConversation _consultationConversation =
      ConsultationConversation();
  bool _openingAssessmentChat = false;
  int _screenVisit = 0;
  AssessmentPerson? _assessmentPerson;
  QuestionnaireCycle? _visitCycle;
  // Dùng 13 câu khi còn trong chu kỳ, 17 câu khi đến hạn đánh giá đầy đủ.
  List<Question> get _visitQuestions => _visitCycle?.previous == null
      ? WeightedQuestionnaire.questions
      : WeightedQuestionnaire.followUpQuestions;
  bool _savingAssessment = false;
  bool _historyEntry = false;
  int _historyRequest = 0;

  static String _scopeFor(LocalAccount? account) => account == null
      ? 'guest'
      : 'account:${account.storageId.isEmpty ? account.primaryContact : account.storageId}';
  String get _guideScope => _scopeFor(widget.account);

  List<GuidedTourStep> get _guideSteps => [
    GuidedTourStep(
      target: _assessmentGuideKey,
      title: 'Bắt đầu đánh giá',
      description: 'Thêm ảnh lưỡi và trả lời bảng hỏi.',
    ),
    GuidedTourStep(
      target: _navGuideKeys['consultation']!,
      title: 'Xem tư vấn',
      description: 'Mở mục Tư vấn để xem giải thích kết quả và gợi ý chăm sóc.',
    ),
    GuidedTourStep(
      target: _navGuideKeys['history']!,
      title: 'Xem lại kết quả',
      description:
          'Mục Lịch sử lưu các lần đánh giá theo tài khoản để bạn xem lại.',
    ),
    GuidedTourStep(
      target: _navGuideKeys['account']!,
      title: 'Quản lý tài khoản',
      description: 'Cập nhật thông tin và mở lịch chăm sóc tại mục Cá nhân.',
    ),
    GuidedTourStep(
      target: _menuGuideKey,
      title: 'Cài đặt và hướng dẫn',
      description: 'Mở menu để đổi cỡ chữ, cài đặt nhắc nhở hoặc xem lại hướng dẫn bất cứ lúc nào.',
    ),
  ];

  Future<void> _loadGuideOffer() async {
    final request = ++_guideOfferRequest;
    final scope = _guideScope;
    final offer = await _guidePreferences.shouldOffer(scope);
    if (mounted && request == _guideOfferRequest && scope == _guideScope) {
      setState(() => _showGuideOffer = offer);
    }
  }

  void _startGuide() {
    if (_guideActive || _savingAssessment || _signingOut || _openingSignIn) {
      return;
    }
    _scaffoldKey.currentState?.closeDrawer();
    _navigate(AppScreenState.home);
    _showNavigation();
    setState(() {
      _guideActive = true;
      _guideIndex = 0;
      _guideRect = null;
    });
    unawaited(_positionGuide());
  }

  // Đo lại vị trí nút hướng dẫn sau khi giao diện thay đổi.
  Future<void> _positionGuide() async {
    final request = ++_guideLayoutRequest;
    bool current() => mounted && _guideActive && request == _guideLayoutRequest;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !current()) return;
    final targetContext = _guideSteps[_guideIndex].target.currentContext;
    if (targetContext == null || !targetContext.mounted) {
      _finishGuide(completed: false);
      return;
    }
    await Scrollable.ensureVisible(
      targetContext,
      alignment: 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !current() || !targetContext.mounted) return;
    final target = targetContext.findRenderObject();
    final host = _guideHostKey.currentContext?.findRenderObject();
    if (target is! RenderBox ||
        host is! RenderBox ||
        !target.attached ||
        !target.hasSize) {
      _finishGuide(completed: false);
      return;
    }
    final position = target.localToGlobal(Offset.zero, ancestor: host);
    setState(() => _guideRect = position & target.size);
  }

  void _moveGuide(int delta) {
    if (!_guideActive || _guideRect == null) return;
    final next = _guideIndex + delta;
    if (next >= _guideSteps.length) {
      _finishGuide(completed: true);
      return;
    }
    if (next < 0) return;
    setState(() {
      _guideIndex = next;
      _guideRect = null;
    });
    unawaited(_positionGuide());
  }

  void _finishGuide({required bool completed}) {
    ++_guideLayoutRequest;
    ++_guideOfferRequest;
    final scope = _guideScope;
    setState(() {
      _guideActive = false;
      _guideRect = null;
      _showGuideOffer = false;
    });
    unawaited(_guidePreferences.markSeen(scope, completed: completed));
  }

  String get _displayName {
    final saved = CareScheduleRepository.instance.cachedProfile?.displayName;
    if (saved == null || saved == 'Thành viên BreathCare') {
      return widget.account?.name ?? '';
    }
    return saved;
  }

  Future<bool> _requireSignIn() async {
    if (_signingOut || _savingAssessment || _openingSignIn) return false;
    if (widget.account != null) return true;
    _openingSignIn = true;
    try {
      return await widget.onSignIn(context);
    } finally {
      _openingSignIn = false;
    }
  }

  // Khách chỉ được mở các màn hình không cần dữ liệu cá nhân.
  bool _requiresAccount(AppScreenState screen) => switch (screen) {
    AppScreenState.home ||
    AppScreenState.consultation ||
    AppScreenState.settings ||
    AppScreenState.applicationSettings ||
    AppScreenState.about => false,
    _ => true,
  };

  Future<void> _openScreen(AppScreenState screen) async {
    if (_signingOut || _savingAssessment || _guideActive) return;
    if (_requiresAccount(screen) && !await _requireSignIn()) return;
    if (!mounted || screen == _currentScreen) return;
    if (screen == AppScreenState.notificationInbox) {
      _notificationBackScreen = _currentScreen;
      _notificationSection = NotificationSection.all;
      _navigate(screen);
      await CareNotificationService.markRead();
      if (mounted) unawaited(_refreshNotifications());
      return;
    }
    if (screen == AppScreenState.personalSettings) {
      _personalBackScreen = _currentScreen == AppScreenState.account
          ? AppScreenState.account
          : AppScreenState.settings;
    }
    if (screen == AppScreenState.reminderSettings) {
      _reminderBackScreen = _currentScreen == AppScreenState.careCalendar
          ? AppScreenState.careCalendar
          : AppScreenState.notificationInbox;
    }
    if (screen == AppScreenState.careCalendar) {
      _calendarBackScreen = switch (_currentScreen) {
        AppScreenState.notificationInbox => AppScreenState.notificationInbox,
        AppScreenState.consultation => AppScreenState.consultation,
        _ => AppScreenState.account,
      };
    }
    if (screen == AppScreenState.about) {
      _aboutBackScreen = _currentScreen == AppScreenState.notificationInbox
          ? AppScreenState.notificationInbox
          : AppScreenState.settings;
    }
    _navigate(screen);
  }

  Future<void> _signOut() async {
    if (_signingOut || _savingAssessment) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Đăng xuất')),
        content: Text(context.tr('Bạn có muốn đăng xuất khỏi BreathCare?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Hủy')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Đăng xuất')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut();
      if (mounted) _navigate(AppScreenState.home);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Không thể đăng xuất. Vui lòng thử lại.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  CareNotificationState _notificationState = const CareNotificationState();
  int get _unreadNotifications => _notificationState.unreadCount;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CareNotificationService.watch(() => unawaited(_refreshNotifications()));
    unawaited(_refreshNotifications());
    unawaited(_loadGuideOffer());
  }

  @override
  void didUpdateWidget(covariant BreathCareAppNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account == widget.account) return;
    if (_scopeFor(oldWidget.account) != _guideScope) {
      ++_guideLayoutRequest;
      _guideActive = false;
      _guideRect = null;
      _showGuideOffer = false;
      unawaited(_loadGuideOffer());
    }
    _notificationState = const CareNotificationState();
    // Đổi tài khoản thì bắt đầu cuộc trò chuyện mới.
    if (oldWidget.account?.storageId != widget.account?.storageId) {
      _consultationConversation = ConsultationConversation();
      if (oldWidget.account != null) _navigate(AppScreenState.home);
    }
    unawaited(_refreshNotifications());
  }

  Future<void> _refreshNotifications() async {
    final account = widget.account;
    if (account == null) return;
    final state = await CareNotificationService.state();
    if (!mounted || account != widget.account) return;
    setState(() => _notificationState = state);
    // Tránh mở thông báo giữa lúc người dùng đang đánh giá.
    bool canOpen() =>
        !_savingAssessment &&
        !_signingOut &&
        !_openingSignIn &&
        !_guideActive &&
        ModalRoute.of(context)?.isCurrent != false &&
        switch (_currentScreen) {
          AppScreenState.camera ||
          AppScreenState.person ||
          AppScreenState.quiz ||
          AppScreenState.result => false,
          _ => true,
        };
    if (canOpen() &&
        await CareNotificationService.consumeOpen() &&
        mounted &&
        account == widget.account &&
        canOpen()) {
      unawaited(_openScreen(AppScreenState.notificationInbox));
    }
  }

  Future<bool> _saveNotificationPreferences(
    CareNotificationPreferences preferences,
  ) async {
    final account = widget.account;
    if (account == null) return false;
    final saved = await CareNotificationService.setPreferences(
      account.storageId,
      preferences,
    );
    if (saved && mounted && account == widget.account) {
      await _refreshNotifications();
    }
    return saved;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshNotifications());
      _refreshGuideLayout();
    }
  }

  @override
  void didChangeMetrics() => _refreshGuideLayout();

  @override
  void didChangeTextScaleFactor() => _refreshGuideLayout();

  void _refreshGuideLayout() {
    if (mounted && _guideActive) {
      setState(() => _guideRect = null);
      unawaited(_positionGuide());
    }
  }

  void _navigate(
    AppScreenState screen, {
    RecognizedTongueCapture? recognizedCapture,
    ConfirmedTongueCapture? capture,
    FullAssessmentResult? result,
    AppScreenState resultBackScreen = AppScreenState.home,
    AssessmentPerson? person,
    bool historyEntry = false,
  }) {
    if (_savingAssessment || screen == _currentScreen) return;
    _showNavigation();
    final oldCapture = _latestTongueCapture;
    final oldRecognition = _recognizedTongueCapture;
    setState(() {
      _currentScreen = screen;
      _assessmentPerson = person;
      _historyEntry = historyEntry;
      _historyRequest++;
      _recognizedTongueCapture = recognizedCapture;
      _latestTongueCapture = capture;
      _isAnalyzingCoating = false;
      _retakePhotoReason = null;
      _currentResult = result;
      _resultBackScreen = resultBackScreen;
      _screenVisit++;
    });
    if (screen == AppScreenState.home) unawaited(_refreshNotifications());
    if (!identical(capture, oldCapture)) oldCapture?.dispose();
    if (!identical(recognizedCapture, oldRecognition)) {
      oldRecognition?.dispose();
    }
  }

  void _goBack() => _navigate(switch (_currentScreen) {
    AppScreenState.quiz || AppScreenState.person => AppScreenState.camera,
    AppScreenState.result => _resultBackScreen,
    AppScreenState.personalSettings => _personalBackScreen,
    AppScreenState.family => AppScreenState.account,
    AppScreenState.careCalendar => _calendarBackScreen,
    AppScreenState.applicationSettings => AppScreenState.settings,
    AppScreenState.notificationInbox => _notificationBackScreen,
    AppScreenState.notificationSettings => AppScreenState.settings,
    AppScreenState.about => _aboutBackScreen,
    AppScreenState.reminderSettings => _reminderBackScreen,
    _ => AppScreenState.home,
  });

  @override
  void dispose() {
    ++_guideLayoutRequest;
    ++_guideOfferRequest;
    WidgetsBinding.instance.removeObserver(this);
    _navVisible.dispose();
    CareNotificationService.watch(null);
    _recognizedTongueCapture?.dispose();
    _latestTongueCapture?.dispose();
    super.dispose();
  }

  bool get _showBottomBar => _currentScreen == AppScreenState.home;

  void _showNavigation() {
    _scrollDistance = 0;
    _navVisible.value = true;
  }

  bool _handleScroll(ScrollNotification event) {
    final metrics = event.metrics;
    if (!_showBottomBar ||
        _guideActive ||
        event.depth != 0 ||
        metrics.axis != Axis.vertical) {
      return false;
    }
    if (event is ScrollStartNotification) _scrollDistance = 0;
    // Chỉ đổi trạng thái thanh dưới khi người dùng chủ động cuộn.
    if (event is! ScrollUpdateNotification ||
        event.dragDetails == null ||
        metrics.outOfRange) {
      return false;
    }
    final reversed = metrics.axisDirection == AxisDirection.up;
    final delta = (event.scrollDelta ?? 0) * (reversed ? -1 : 1);
    if (delta == 0) return false;
    if (delta.sign != _scrollDistance.sign) _scrollDistance = 0;
    _scrollDistance += delta;
    final atTop = (reversed ? metrics.extentAfter : metrics.extentBefore) == 0;
    if (atTop || _scrollDistance <= -8) {
      _showNavigation();
    } else if (_scrollDistance >= 8) {
      _navVisible.value = false;
    }
    return false;
  }

  Widget _buildNavigation() {
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 16;
    return SafeArea(
      top: false,
      child: ValueListenableBuilder<bool>(
        valueListenable: _navVisible,
        child: BreathCareBottomNav(
          guideKeys: _navGuideKeys,
          selectedTab: 'home',
          onTabSelected: (tab) {
            switch (tab) {
              case 'home':
                unawaited(_openScreen(AppScreenState.home));
              case 'diagnosis':
                unawaited(_openScreen(AppScreenState.camera));
              case 'history':
                unawaited(_openScreen(AppScreenState.history));
              case 'consultation':
                unawaited(_openScreen(AppScreenState.consultation));
              case 'account':
                unawaited(_openScreen(AppScreenState.account));
            }
          },
        ),
        builder: (context, visible, child) => IgnorePointer(
          ignoring: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: visible ? 1 : 0),
              duration: _guideActive || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: child,
              builder: (context, progress, bar) {
                // Giữ nguyên chiều cao vùng cuộn khi thanh dưới di chuyển.
                return Transform.translate(
                  offset: Offset(0, (1 - progress) * bottomClearance),
                  child: FractionalTranslation(
                    translation: Offset(0, 1 - progress),
                    child: bar,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // Phân tích rêu khi làm bảng hỏi và bỏ kết quả nếu người dùng đã đổi ảnh.
  Future<void> _startCoatingAnalysis() async {
    final capture = _recognizedTongueCapture;
    if (capture == null || _isAnalyzingCoating) return;
    bool isCurrent() =>
        mounted &&
        _currentScreen == AppScreenState.quiz &&
        identical(_recognizedTongueCapture, capture);

    setState(() => _isAnalyzingCoating = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!isCurrent()) return;

    ConfirmedTongueCapture? analyzed;
    String? retakeReason;
    try {
      final outcome =
          await OnnxTonguePostCaptureEvaluator.analyzeRecognizedCapture(
            capture,
          );
      analyzed = outcome.capture;
      retakeReason = outcome.retakeReason;
    } catch (_) {
      // Giữ ảnh đã nhận diện để có thể thử lại.
    }
    if (!isCurrent()) {
      analyzed?.dispose();
      return;
    }
    setState(() {
      _isAnalyzingCoating = false;
      _latestTongueCapture = analyzed;
      _retakePhotoReason = retakeReason;
      if (analyzed != null) _recognizedTongueCapture = null;
    });
    if (analyzed != null) capture.dispose();
  }

  // Kiểm tra đủ dữ liệu, tính điểm và lưu thành công trước khi mở kết quả.
  Future<void> _handleQuizComplete(
    Map<String, Set<String>> userAnswers, {
    Map<String, String> userDetails = const <String, String>{},
  }) async {
    final confirmedCapture = _latestTongueCapture;
    final person = _assessmentPerson;
    if (_currentScreen != AppScreenState.quiz ||
        confirmedCapture == null ||
        person == null ||
        _savingAssessment) {
      return;
    }

    final questions = WeightedQuestionnaire.visible(
      _visitQuestions,
      userAnswers,
    );
    if (questions.any(
          (q) => !q.isComplete(userAnswers[q.id] ?? {}, userDetails[q.id]),
        ) ||
        userAnswers.length != questions.length) {
      return;
    }
    final evaluatedBase = WeightedAssessment.evaluate(
      tongue: confirmedCapture.modelOutput,
      person: person,
      previous: _visitCycle?.previous,
      daysUntilFull: _visitCycle?.daysLeft,
      answers: userAnswers,
    );
    final evaluatedResult = evaluatedBase.copyWith(
      tongueSegmentation: confirmedCapture.modelOutput,
    );

    setState(() => _savingAssessment = true);
    try {
      final photo = await _encodePng(confirmedCapture.capturedImage);
      final overlay = await _encodePng(confirmedCapture.overlayImage);
      if (photo == null) throw StateError('Missing assessment photo');
      final media = AssessmentMedia(photoPng: photo, overlayPng: overlay);
      if (BreathCareDatabase.instance.isOpen) {
        await AssessmentHistoryRepository.instance.saveAssessmentAsync(
          evaluatedResult,
          answers: userAnswers,
          details: userDetails,
          questions: questions,
          person: person,
          media: media,
        );
      } else {
        throw StateError('Assessment storage unavailable');
      }
      // Lượt chụp hộ không thay đổi lịch nhắc của chủ tài khoản.
      if (person.isSelf) {
        unawaited(_syncOwnCare(evaluatedResult, userAnswers, questions));
      }
      if (!mounted) return;
      setState(() => _savingAssessment = false);
      _navigate(
        AppScreenState.result,
        result: evaluatedResult,
        capture: confirmedCapture,
        person: person,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _savingAssessment = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Chưa lưu được ảnh và kết quả. Vui lòng bấm gửi lại.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _syncOwnCare(
    FullAssessmentResult result,
    Map<String, Set<String>> answers,
    List<Question> questions,
  ) async {
    try {
      final ownHistory =
          (await AssessmentHistoryRepository.instance.loadSummaries())
              .where((item) => item.person?.isSelf == true)
              .toList();
      await CareScheduleRepository.instance.syncRemindersFromAssessment(
        result: result,
        answers: answers,
        questions: questions,
        progressTrend: AssessmentHistoryRepository.instance
            .calculateProgressTrend(items: ownHistory),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Đã lưu kết quả. Chưa cập nhật được lịch chăm sóc.'),
            ),
          ),
        );
      }
    }
  }

  Future<Uint8List?> _encodePng(ui.Image? image) async {
    if (image == null) return null;
    final copy = image.clone();
    try {
      final bytes = await copy.toByteData(format: ui.ImageByteFormat.png);
      return bytes?.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
    } finally {
      copy.dispose();
    }
  }

  Future<ui.Image> _decodePng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  // Mở kết quả hoặc tư vấn theo đúng mã lượt đã chọn.
  Future<void> _openHistoryItem(
    AssessmentHistorySummary summary, {
    bool consultation = false,
    VoidCallback? onOpenConsultationSchedule,
  }) async {
    final origin = _currentScreen;
    final request = ++_historyRequest;
    ui.Image? photo;
    ui.Image? overlay;
    try {
      final entry = await AssessmentHistoryRepository.instance.loadEntry(
        summary.id,
      );
      if (entry == null) throw StateError('Assessment unavailable');
      final (:item, :media) = entry;
      if (consultation) {
        if (!mounted ||
            _currentScreen != origin ||
            request != _historyRequest) {
          return;
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (routeContext) => BreathCareConsultationPage(
              result: item.fullResult,
              person: item.person,
              onShowVisitGuidance: () =>
                  _showContactDoctorDialog(person: item.person),
              onOpenCareSchedule: item.person?.isSelf == false
                  ? null
                  : () {
                      Navigator.of(routeContext).pop();
                      if (onOpenConsultationSchedule != null) {
                        onOpenConsultationSchedule();
                      } else {
                        unawaited(_openScreen(AppScreenState.careCalendar));
                      }
                    },
            ),
          ),
        );
        return;
      }
      if (media != null) {
        try {
          photo = await _decodePng(media.photoPng);
        } catch (_) {
          // Vẫn cho xem điểm nếu ảnh lưu bị hỏng.
        }
        if (photo != null && media.overlayPng != null) {
          try {
            overlay = await _decodePng(media.overlayPng!);
          } catch (_) {
            // Vẫn hiển thị ảnh gốc nếu lớp rêu bị hỏng.
          }
        }
      }
      if (!mounted || _currentScreen != origin || request != _historyRequest) {
        photo?.dispose();
        overlay?.dispose();
        return;
      }
      var result = item.fullResult;
      if (photo != null) {
        final geometry = result.tongueSegmentation;
        final transform =
            TonguePortrait.fromHistory(photo, geometry) ??
            TonguePortrait.rotate(photo.width, photo.height, 0);
        if (overlay != null &&
            (overlay.width != photo.width || overlay.height != photo.height)) {
          overlay.dispose();
          overlay = null;
        }
        if (!transform.unchanged) {
          final original = photo;
          photo = transform.render(original);
          original.dispose();
          if (overlay != null) {
            final mask = overlay;
            overlay = transform.render(mask, overlay: true);
            mask.dispose();
          }
          if (geometry != null) {
            result = result.copyWith(
              tongueSegmentation: transform.transform(geometry),
            );
          }
        }
      }
      _navigate(
        AppScreenState.result,
        result: result,
        person: item.person,
        historyEntry: true,
        resultBackScreen: origin,
        capture: photo == null
            ? null
            : ConfirmedTongueCapture(
                capturedImage: photo,
                overlayImage: overlay,
                coatingOnlyOverlayImage: null,
                modelOutput:
                    result.tongueSegmentation ??
                    TongueSegmentationModelOutput(
                      regions: result.tongueRegions,
                    ),
              ),
      );
    } catch (_) {
      photo?.dispose();
      overlay?.dispose();
      if (mounted && request == _historyRequest) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Chưa mở được kết quả đã lưu. Vui lòng thử lại.'),
            ),
          ),
        );
      }
    }
  }

  // Chuyển lượt đang xem sang trợ lý, kể cả khi đó là lượt cũ.
  Future<void> _openAssessmentChat() async {
    final result = _currentResult;
    if (result == null || _openingAssessmentChat) return;
    _openingAssessmentChat = true;
    _consultationConversation.attachResult(
      result,
      personLabel: _assessmentPerson?.displayLabel,
    );
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (routeContext) {
            void closePage() => Navigator.of(routeContext).pop();
            return Scaffold(
              backgroundColor: BreathCareColors.background,
              body: Column(
                children: [
                  BreathCareTopBar(
                    title: 'Tư vấn',
                    onBack: closePage,
                    onMenuClick: closePage,
                    onNotificationClick: closePage,
                  ),
                  Expanded(child: _buildConsultation(closePage: closePage)),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      _openingAssessmentChat = false;
    }
  }

  BreathCareConsultationScreen _buildConsultation({VoidCallback? closePage}) {
    void openDestination(AppScreenState destination) {
      closePage?.call();
      if (closePage != null && destination == AppScreenState.careCalendar) {
        _calendarBackScreen = AppScreenState.consultation;
        _navigate(destination);
        return;
      }
      unawaited(_openScreen(destination));
    }

    void openCalendar() => openDestination(AppScreenState.careCalendar);

    return BreathCareConsultationScreen(
      key: ValueKey(widget.account?.storageId),
      conversation: _consultationConversation,
      signedIn: widget.account != null,
      onSignIn: _requireSignIn,
      onStartAssessment: () => openDestination(AppScreenState.camera),
      onOpenResult: (item) => _openHistoryItem(
        item,
        consultation: true,
        onOpenConsultationSchedule: openCalendar,
      ),
      onShowVisitGuidance: _showContactDoctorDialog,
      onOpenCalendar: openCalendar,
    );
  }

  void _showContactDoctorDialog({AssessmentPerson? person}) {
    final hasAddress =
        (person ?? _assessmentPerson)?.address.isNotEmpty ?? false;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr('Hướng dẫn đi khám'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          context.tr(
            hasAddress
                ? 'Bạn có thể tìm phòng khám Răng – Hàm – Mặt gần địa chỉ đã nhập. Nếu đã có kết quả đánh giá, hãy mang theo để trao đổi khi khám.'
                : 'Bạn có thể chọn phòng khám Răng – Hàm – Mặt thuận tiện. Nếu đã có kết quả đánh giá, hãy mang theo để trao đổi khi khám.',
          ),
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              context.tr('Đã hiểu'),
              style: TextStyle(
                color: BreathCareColors.primaryDark,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer() {
    final account = widget.account;
    return Drawer(
      backgroundColor: BreathCareColors.surface,
      semanticLabel: 'Menu BreathCare',
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
          children: [
            Material(
              color: BreathCareColors.primaryDark,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                minTileHeight: 68,
                leading: Icon(
                  account == null ? Icons.login : Icons.account_circle_outlined,
                ),
                iconColor: Colors.white,
                textColor: Colors.white,
                title: Text(
                  account == null ? context.tr('Đăng nhập') : _displayName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: account == null
                    ? null
                    : Text(
                        account.primaryContact,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: account == null
                    ? const Icon(Icons.chevron_right)
                    : null,
                onTap: account == null
                    ? () {
                        _scaffoldKey.currentState?.closeDrawer();
                        unawaited(_requireSignIn());
                      }
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            for (final (screen, title, icon) in _destinations)
              ListTile(
                leading: Icon(icon),
                title: Text(context.tr(title)),
                trailing: account == null && _requiresAccount(screen)
                    ? const Icon(Icons.lock_outline, size: 18)
                    : null,
                selected: _currentScreen == screen,
                selectedColor: BreathCareColors.primaryDark,
                selectedTileColor: BreathCareColors.primaryTint,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onTap: () {
                  _scaffoldKey.currentState?.closeDrawer();
                  unawaited(_openScreen(screen));
                },
              ),
            ListTile(
              leading: const Icon(Icons.help_outline),
              title: Text(context.tr('Hướng dẫn sử dụng')),
              onTap: _startGuide,
            ),
            if (account != null) ...[
              const Divider(height: 24),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(
                  context.tr(_signingOut ? 'Đang đăng xuất…' : 'Đăng xuất'),
                ),
                enabled: !_signingOut,
                onTap: () {
                  _scaffoldKey.currentState?.closeDrawer();
                  unawaited(_signOut());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  String? get _headerTitle => switch (_currentScreen) {
    AppScreenState.home => 'Trang chủ',
    AppScreenState.dailyCare => 'Chăm sóc hàng ngày',
    AppScreenState.history => 'Lịch sử chẩn đoán',
    AppScreenState.consultation => 'Tư vấn',
    AppScreenState.account => 'Cá nhân',
    AppScreenState.family => 'Thông tin thân nhân',
    AppScreenState.careCalendar => 'Lịch tư vấn và chăm sóc',
    AppScreenState.settings => 'Cài đặt',
    AppScreenState.personalSettings => 'Thông tin cá nhân',
    AppScreenState.applicationSettings => 'Cài đặt ứng dụng',
    AppScreenState.notificationInbox => 'Thông báo',
    AppScreenState.notificationSettings => 'Cài đặt thông báo',
    AppScreenState.reminderSettings => 'Lịch nhắc chăm sóc',
    AppScreenState.about => 'Về chúng tôi',
    _ => null,
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        !_guideActive && (_currentScreen == AppScreenState.home || _drawerOpen),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _guideActive) {
        _finishGuide(completed: false);
        return;
      }
      if (!didPop && !_drawerOpen && _currentScreen != AppScreenState.camera) {
        _goBack();
      }
    },
    child: Stack(
      key: _guideHostKey,
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: _guideActive,
          child: AbsorbPointer(
            absorbing: _guideActive,
            child: Scaffold(
              key: _scaffoldKey,
              drawer: _currentScreen == AppScreenState.home
                  ? _buildDrawer()
                  : null,
              drawerEnableOpenDragGesture:
                  _currentScreen == AppScreenState.home && !_guideActive,
              onDrawerChanged: (open) => setState(() => _drawerOpen = open),
              backgroundColor: BreathCareColors.background,
              extendBody: _showBottomBar,
              bottomNavigationBar: _showBottomBar ? _buildNavigation() : null,
              body: Column(
                children: [
                  if (_headerTitle case final title?)
                    BreathCareTopBar(
                      menuGuideKey: _menuGuideKey,
                      onShowGuide: _currentScreen == AppScreenState.home
                          ? _startGuide
                          : null,
                      title: title,
                      onBack: _currentScreen == AppScreenState.home
                          ? null
                          : _goBack,
                      unreadCount: widget.account == null
                          ? 0
                          : _unreadNotifications,
                      onMenuClick: () =>
                          _scaffoldKey.currentState?.openDrawer(),
                      onNotificationClick: () =>
                          _openScreen(AppScreenState.notificationInbox),
                    ),
                  Expanded(
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: (event) {
                        if (event.depth == 0 &&
                            event.metrics.axis == Axis.vertical &&
                            event.metrics.maxScrollExtent <=
                                event.metrics.minScrollExtent) {
                          _showNavigation();
                        }
                        return false;
                      },
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _handleScroll,
                        child: ScreenEntrance(
                          key: ValueKey(_screenVisit),
                          child: _buildCurrentScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_guideActive)
          Positioned.fill(
            child: GuidedTourOverlay(
              step: _guideSteps[_guideIndex],
              index: _guideIndex,
              total: _guideSteps.length,
              targetRect: _guideRect,
              onNext: () => _moveGuide(1),
              onPrevious: _guideIndex == 0 ? null : () => _moveGuide(-1),
              onClose: () => _finishGuide(completed: false),
            ),
          ),
      ],
    ),
  );

  // Nối thao tác của từng màn hình với bước tiếp theo.
  Widget _buildCurrentScreen() {
    switch (_currentScreen) {
      case AppScreenState.home:
        return BreathCareHomeScreen(
          assessmentGuideKey: _assessmentGuideKey,
          onShowGuide: _startGuide,
          showGuideOffer: _showGuideOffer,
          signedIn: widget.account != null,
          onStartAssessment: () => _openScreen(AppScreenState.camera),
          onViewHistory: () => _openScreen(AppScreenState.history),
          onOpenCare: () => _openScreen(AppScreenState.dailyCare),
          onOpenConsultation: () => _openScreen(AppScreenState.consultation),
          onOpenSettings: () => _openScreen(AppScreenState.settings),
        );

      case AppScreenState.camera:
        final visit = _screenVisit;
        return BreathCareCameraScreen(
          onBackToHome: _goBack,
          onProceedToQuiz: (capture) {
            if (!mounted || _screenVisit != visit) {
              capture.dispose();
              return;
            }
            _navigate(AppScreenState.person, recognizedCapture: capture);
          },
        );

      case AppScreenState.person:
        return BreathCarePersonScreen(
          initialName: _displayName,
          profile: CareScheduleRepository.instance.cachedProfile,
          onBack: _goBack,
          onSave: (person) async {
            if (person.isSelf && BreathCareDatabase.instance.isOpen) {
              final profile = await CareScheduleRepository.instance
                  .getProfile();
              await CareScheduleRepository.instance.updateProfile(
                profile.copyWith(
                  ageGroup: person.ageGroup,
                  age: person.age,
                  gender: person.gender,
                  occupation: person.occupation,
                  address: person.address,
                  phone: person.phone,
                ),
              );
            }
            if (!mounted || _currentScreen != AppScreenState.person) return;
            final cycle = await AssessmentHistoryRepository.instance.cycleFor(
              person,
            );
            if (!mounted || _currentScreen != AppScreenState.person) return;
            _visitCycle = cycle;
            _navigate(
              AppScreenState.quiz,
              recognizedCapture: _recognizedTongueCapture,
              person: person,
            );
            unawaited(_startCoatingAnalysis());
          },
        );

      case AppScreenState.quiz:
        return BreathCareQuizScreen(
          questions: _visitQuestions,
          isSaving: _savingAssessment,
          assessedPersonLabel: _assessmentPerson?.displayLabel,
          onBack: _goBack,
          isAnalyzingCoating: _isAnalyzingCoating,
          retakePhotoReason: _retakePhotoReason,
          onRetakePhoto: _goBack,
          onRetryCoating:
              !_isAnalyzingCoating &&
                  _retakePhotoReason == null &&
                  _recognizedTongueCapture != null
              ? () => unawaited(_startCoatingAnalysis())
              : null,
          onCompleteQuiz: _handleQuizComplete,
          onCompleteQuizWithDetails: (answers, details) =>
              _handleQuizComplete(answers, userDetails: details),
        );

      case AppScreenState.result:
        return BreathCareResultScreen(
          result: _currentResult!,
          assessedPersonLabel: _assessmentPerson?.displayLabel,
          assessedPerson: _assessmentPerson,
          historyEntry: _historyEntry,
          capturedImage: _latestTongueCapture?.capturedImage,
          overlayImage: _latestTongueCapture?.overlayImage,
          coatingOnlyOverlayImage:
              _latestTongueCapture?.coatingOnlyOverlayImage,
          onBackToHome: _goBack,
          onStartNewAssessment: () => _navigate(AppScreenState.camera),
          onShowVisitGuidance: _showContactDoctorDialog,
          onOpenConsultation: _openAssessmentChat,
          onOpenCareSchedule: _assessmentPerson?.isSelf == false
              ? null
              : () => _navigate(AppScreenState.dailyCare),
        );

      case AppScreenState.history:
        return BreathCareHistoryScreen(
          onSelectAssessment: _openHistoryItem,
          onStartNewAssessment: () => _navigate(AppScreenState.camera),
        );

      case AppScreenState.consultation:
        return _buildConsultation();

      case AppScreenState.account:
        final account = widget.account;
        if (account == null) return const SizedBox.shrink();
        return BreathCareAccountScreen(
          name: _displayName,
          contact: account.primaryContact,
          onEditProfile: () => _openScreen(AppScreenState.personalSettings),
          onOpenFamily: () => _openScreen(AppScreenState.family),
          onOpenCalendar: () => _openScreen(AppScreenState.careCalendar),
          onOpenResult: _openHistoryItem,
        );

      case AppScreenState.personalSettings:
        final account = widget.account;
        if (account == null) return const SizedBox.shrink();
        return BreathCarePersonalSettings(account: account, onSaved: _goBack);

      case AppScreenState.family:
        return const BreathCareFamilySettings();

      case AppScreenState.careCalendar:
        return BreathCareCareCalendar(
          unreadNotifications: _unreadNotifications,
          onOpenRecurringReminders: () =>
              _openScreen(AppScreenState.reminderSettings),
        );

      case AppScreenState.settings:
        return BreathCareSettingsScreen(
          onPersonal: () => _openScreen(AppScreenState.personalSettings),
          onApplication: () => _openScreen(AppScreenState.applicationSettings),
          onNotifications: () =>
              _openScreen(AppScreenState.notificationSettings),
          onAbout: () => _openScreen(AppScreenState.about),
        );

      case AppScreenState.notificationSettings:
        return BreathCareNotificationSettingsScreen(
          notificationState: _notificationState,
          onSaved: _saveNotificationPreferences,
        );

      case AppScreenState.notificationInbox:
        return BreathCareNotificationsScreen(
          section: _notificationSection,
          onSectionChanged: (section) =>
              setState(() => _notificationSection = section),
          notificationState: _notificationState,
          onOpenResult: _openHistoryItem,
          onManageReminders: () => _openScreen(AppScreenState.reminderSettings),
          onOpenCalendar: () => _openScreen(AppScreenState.careCalendar),
          onOpenConsultation: (item) =>
              _openHistoryItem(item, consultation: true),
          onShowVisitGuidance: _showContactDoctorDialog,
          onOpenAbout: () => _openScreen(AppScreenState.about),
        );

      case AppScreenState.about:
        return const BreathCareAboutScreen();

      case AppScreenState.dailyCare:
      case AppScreenState.applicationSettings:
      case AppScreenState.reminderSettings:
        return BreathCareProfileScreen(
          account: widget.account,
          section: switch (_currentScreen) {
            AppScreenState.applicationSettings =>
              BreathCareProfileSection.application,
            AppScreenState.reminderSettings =>
              BreathCareProfileSection.reminders,
            _ => BreathCareProfileSection.dailyCare,
          },
          applicationPreferences:
              _currentScreen == AppScreenState.applicationSettings &&
                  widget.onTextSizeChanged != null
              ? BreathCareTextSizeSettings(
                  size: widget.textSize,
                  onChanged: widget.onTextSizeChanged!,
                )
              : null,
          onViewHistory: () => _navigate(AppScreenState.history),
        );
    }
  }
}
