import 'package:material_ui/material_ui.dart';

import 'theme/breath_care_theme.dart';

class BreathCareMark extends StatelessWidget {
  const BreathCareMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/breathcare_mark.png',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class BreathCareSplashScreen extends StatelessWidget {
  const BreathCareSplashScreen({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BreathCareColors.background,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BreathCareMark(size: 88),
              const SizedBox(height: 18),
              const Text(
                'BreathCare AI',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: BreathCareColors.primaryDark,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 22),
              if (onRetry == null)
                const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    semanticsLabel: 'Đang mở BreathCare',
                  ),
                )
              else ...[
                const Text(
                  'Không thể mở dữ liệu tài khoản.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: BreathCareColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class BreathCareOnboardingScreen extends StatefulWidget {
  const BreathCareOnboardingScreen({
    super.key,
    required this.finishing,
    required this.onFinish,
  });

  final bool finishing;
  final VoidCallback onFinish;

  @override
  State<BreathCareOnboardingScreen> createState() =>
      _BreathCareOnboardingScreenState();
}

class _BreathCareOnboardingScreenState
    extends State<BreathCareOnboardingScreen> {
  static const _pages = [
    (
      title: 'Bắt đầu bằng ảnh lưỡi',
      description:
          'Đặt lưỡi vào khung chụp, rồi trả lời vài câu hỏi về hơi thở.',
      icon: Icons.document_scanner_outlined,
      accent: Icons.camera_alt_outlined,
    ),
    (
      title: 'Hiểu kết quả đánh giá',
      description: 'Xem kết quả, vùng lưỡi đã phân tích và gợi ý chăm sóc.',
      icon: Icons.assignment_outlined,
      accent: Icons.stacked_bar_chart_outlined,
    ),
    (
      title: 'Theo dõi chăm sóc',
      description: 'Mở lại kết quả, xem tư vấn và đặt lịch nhắc phù hợp.',
      icon: Icons.calendar_month_outlined,
      accent: Icons.notifications_outlined,
    ),
    (
      title: 'Luôn có hướng dẫn bên bạn',
      description:
          'Chọn Hướng dẫn sử dụng để xem từng nút và biết nên bắt đầu từ đâu.',
      icon: Icons.touch_app_outlined,
      accent: Icons.help_outline,
    ),
  ];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    final finish = widget.finishing ? null : widget.onFinish;
    return Scaffold(
      backgroundColor: BreathCareColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 12, 6),
                  child: Row(
                    children: [
                      const BreathCareMark(size: 32),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'BreathCare AI',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: BreathCareColors.primaryDark,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: finish,
                        child: const Text('Bỏ qua'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    key: const ValueKey('onboarding-pages'),
                    physics: widget.finishing
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemCount: _pages.length + 1,
                    onPageChanged: (index) {
                      if (index == _pages.length) {
                        if (!widget.finishing) widget.onFinish();
                      } else {
                        setState(() => _page = index);
                      }
                    },
                    itemBuilder: (context, index) {
                      if (index == _pages.length) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final page = _pages[index];
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                        children: [
                          AspectRatio(
                            aspectRatio: 1.55,
                            child: _OnboardingArt(
                              icon: page.icon,
                              accent: page.accent,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            page.title,
                            style: const TextStyle(
                              color: BreathCareColors.primaryDark,
                              fontSize: 24,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            page.description,
                            style: const TextStyle(
                              color: BreathCareColors.textSecondary,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        label: 'Trang ${_page + 1} trên ${_pages.length}',
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var index = 0; index < _pages.length; index++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: index == _page ? 24 : 8,
                                height: 8,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: index == _page
                                      ? BreathCareColors.accent
                                      : BreathCareColors.borderStrong,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: widget.finishing
                            ? null
                            : last
                            ? finish
                            : () => _controller.nextPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              ),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          minimumSize: const Size(48, 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                        ),
                        child: Text(last ? 'Đăng ký / Đăng nhập' : 'Tiếp tục'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BreathCareAuthWelcomeScreen extends StatefulWidget {
  const BreathCareAuthWelcomeScreen({
    super.key,
    required this.onRegister,
    required this.onSignIn,
    required this.onExplore,
  });

  final Future<void> Function() onRegister;
  final Future<void> Function() onSignIn;
  final Future<void> Function() onExplore;

  @override
  State<BreathCareAuthWelcomeScreen> createState() =>
      _BreathCareAuthWelcomeScreenState();
}

class _BreathCareAuthWelcomeScreenState
    extends State<BreathCareAuthWelcomeScreen> {
  bool _busy = false;

  Future<void> _open(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BreathCareColors.background,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: BreathCareMark(size: 76)),
                const SizedBox(height: 24),
                const Text(
                  'Chào mừng đến với BreathCare',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    color: BreathCareColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tạo tài khoản để lưu kết quả và theo dõi việc chăm sóc của bạn.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  key: const ValueKey('welcome-register'),
                  onPressed: _busy ? null : () => _open(widget.onRegister),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: const Text('Đăng ký'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const ValueKey('welcome-sign-in'),
                  onPressed: _busy ? null : () => _open(widget.onSignIn),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: const Text('Đăng nhập'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy ? null : () => _open(widget.onExplore),
                  child: const Text('Khám phá trước'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _OnboardingArt extends StatelessWidget {
  const _OnboardingArt({required this.icon, required this.accent});

  final IconData icon;
  final IconData accent;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [BreathCareColors.primaryDark, BreathCareColors.primary],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final unit = constraints.maxHeight;
            return Stack(
              alignment: Alignment.center,
              children: [
                for (final ratio in [1.26, .98, .70])
                  Container(
                    width: unit * ratio,
                    height: unit * ratio,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: BreathCareColors.primaryContainer.withValues(
                          alpha: .22,
                        ),
                      ),
                    ),
                  ),
                Container(
                  width: unit * .56,
                  height: unit * .56,
                  decoration: BoxDecoration(
                    color: BreathCareColors.primaryContainer,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Icon(
                    icon,
                    size: unit * .3,
                    color: BreathCareColors.primary,
                  ),
                ),
                Positioned(
                  right: constraints.maxWidth * .21,
                  bottom: unit * .18,
                  child: CircleAvatar(
                    radius: unit * .12,
                    backgroundColor: BreathCareColors.accent,
                    foregroundColor: BreathCareColors.onAccent,
                    child: Icon(accent, size: unit * .13),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
