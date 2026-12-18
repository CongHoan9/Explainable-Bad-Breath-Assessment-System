import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';

import 'theme/breath_care_theme.dart';

class BreathCareMark extends StatelessWidget {
  const BreathCareMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: const _BreathCareMarkPainter(),
    ),
  );
}

class _BreathCareMarkPainter extends CustomPainter {
  const _BreathCareMarkPainter();

  static const double _viewBoxSize = 493.0;
  static const Color _navy = Color(0xFF213671);
  static const Color _orange = Color(0xFFF26522);

  static final Path _leftArcPath = _buildCubicPath(
    341.025940,
    461.998657,
    const [
      323.687134,
      469.827667,
      305.915314,
      474.736389,
      287.590424,
      478.117249,
      268.459900,
      481.646759,
      249.139847,
      481.975189,
      229.990341,
      480.654877,
      214.432098,
      479.582214,
      198.847260,
      476.418243,
      183.692169,
      472.545959,
      159.947601,
      466.478973,
      137.650711,
      456.411560,
      117.685356,
      442.129089,
      104.663467,
      432.813721,
      91.669571,
      423.011963,
      80.519646,
      411.612274,
      49.157001,
      379.546997,
      27.778515,
      341.624603,
      19.032417,
      297.292603,
      16.482437,
      284.367279,
      15.043280,
      271.151001,
      14.090528,
      257.996002,
      11.330319,
      219.884689,
      19.121155,
      183.696167,
      34.934055,
      149.048065,
      44.148399,
      128.858261,
      55.980415,
      110.425179,
      70.673042,
      93.813370,
      73.528786,
      90.584610,
      76.336243,
      87.303589,
      79.357384,
      84.235123,
      80.664963,
      82.907074,
      82.458290,
      82.057281,
      84.972137,
      81.257538,
      53.178707,
      152.881653,
      52.812519,
      224.036911,
      90.791290,
      292.581512,
      128.640930,
      360.893097,
      187.851257,
      401.088318,
      265.746765,
      409.620850,
      343.893097,
      418.180878,
      409.557800,
      390.732849,
      462.706024,
      332.758575,
      463.212830,
      333.081787,
      463.719635,
      333.404999,
      464.226440,
      333.728241,
      463.170807,
      337.088104,
      462.474182,
      340.615112,
      461.000763,
      343.780518,
      452.013733,
      363.088043,
      440.922180,
      381.042786,
      427.199890,
      397.434143,
      404.814728,
      424.173492,
      377.831909,
      444.807648,
      346.435181,
      459.795685,
      344.795746,
      460.578339,
      343.071381,
      461.183136,
      341.025940,
      461.998657,
    ],
  );

  static final Path _rightArcPath = _buildCubicPath(
    472.682495,
    181.451447,
    const [
      475.035370,
      192.498520,
      477.292755,
      203.157639,
      479.409851,
      213.844559,
      480.049805,
      217.075058,
      480.597229,
      220.375412,
      480.676544,
      223.656097,
      480.948181,
      234.890625,
      481.581696,
      246.162964,
      480.966431,
      257.359863,
      480.287659,
      269.712463,
      478.323822,
      281.991486,
      477.035645,
      294.314667,
      476.241821,
      301.908569,
      472.350067,
      307.631561,
      467.413849,
      313.273895,
      453.444061,
      329.242126,
      437.423828,
      342.811737,
      419.819672,
      354.424561,
      391.797211,
      372.909943,
      360.996521,
      384.999908,
      327.794830,
      389.561920,
      310.456116,
      391.944275,
      292.696320,
      391.268555,
      275.125000,
      391.928192,
      274.381378,
      391.956116,
      273.620331,
      391.520477,
      271.477112,
      390.895172,
      273.969757,
      389.162537,
      275.490021,
      387.918488,
      277.174561,
      386.964508,
      290.571960,
      379.377289,
      304.549438,
      372.666107,
      317.311462,
      364.134277,
      349.104187,
      342.879791,
      373.926056,
      315.007111,
      392.757965,
      281.682404,
      408.111725,
      254.512421,
      417.570648,
      225.381424,
      421.728210,
      194.625870,
      424.301697,
      175.588470,
      424.624084,
      156.421448,
      422.242249,
      137.162766,
      420.141602,
      120.177963,
      416.735199,
      103.596779,
      411.686890,
      87.292931,
      411.181915,
      85.662018,
      411.213989,
      83.864799,
      411.738098,
      81.818680,
      442.068939,
      108.791321,
      460.639465,
      142.875229,
      472.682495,
      181.451447,
    ],
  );

  static final Path _topArcPath = _buildCubicPath(376.995789, 98.997925, const [
    352.920563,
    78.332260,
    325.689484,
    64.558167,
    295.244019,
    56.997616,
    277.937469,
    52.699852,
    260.350311,
    50.372467,
    242.560440,
    51.102215,
    215.924011,
    52.194851,
    190.228210,
    57.737507,
    165.865189,
    68.982307,
    147.028046,
    77.676636,
    129.576935,
    88.414970,
    114.662575,
    102.917862,
    107.369652,
    110.009583,
    100.579109,
    117.616508,
    93.488274,
    124.919456,
    92.682701,
    125.749130,
    91.404144,
    126.119537,
    90.344902,
    126.702911,
    90.416748,
    125.114044,
    90.085213,
    123.371544,
    90.622841,
    121.960106,
    95.982903,
    107.888184,
    103.052170,
    94.738022,
    111.929115,
    82.539001,
    125.850754,
    63.407364,
    143.079880,
    48.029877,
    163.500336,
    36.111259,
    180.261078,
    26.328686,
    198.219131,
    19.622274,
    217.213104,
    16.194336,
    233.664505,
    13.225267,
    250.328995,
    13.293129,
    267.047791,
    14.884145,
    287.643585,
    16.844109,
    306.952728,
    22.952265,
    325.217773,
    32.189377,
    338.060760,
    38.684414,
    349.683319,
    47.159512,
    360.500061,
    56.835014,
    378.257202,
    72.718651,
    391.639404,
    91.635513,
    401.539734,
    113.138924,
    403.511505,
    117.421661,
    404.892334,
    121.976479,
    406.376495,
    125.952614,
    396.668457,
    116.960411,
    387.008575,
    108.012817,
    376.995789,
    98.997925,
  ]);

  static Path _buildCubicPath(double mx, double my, List<double> cubics) {
    final path = Path()..moveTo(mx, my);
    for (var i = 0; i < cubics.length; i += 6) {
      path.cubicTo(
        cubics[i],
        cubics[i + 1],
        cubics[i + 2],
        cubics[i + 3],
        cubics[i + 4],
        cubics[i + 5],
      );
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewBoxSize, size.height / _viewBoxSize);

    final navyPaint = Paint()
      ..color = _navy
      ..style = PaintingStyle.fill;
    canvas.drawPath(_leftArcPath, navyPaint);
    canvas.drawPath(_rightArcPath, navyPaint);

    final orangePaint = Paint()
      ..color = _orange
      ..style = PaintingStyle.fill;
    canvas.drawPath(_topArcPath, orangePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
                SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    semanticsLabel: context.tr('Đang mở BreathCare'),
                  ),
                )
              else ...[
                Text(
                  context.tr('Không thể mở dữ liệu tài khoản.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: BreathCareColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: onRetry,
                  child: Text(context.tr('Thử lại')),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Hiển thị bốn trang giới thiệu, cho phép bỏ qua để đến màn hình chào.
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
                        child: Text(context.tr('Bỏ qua')),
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
                            context.tr(page.title),
                            style: const TextStyle(
                              color: BreathCareColors.primaryDark,
                              fontSize: 24,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.tr(page.description),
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
                        label: context.tr(
                          'Trang ${_page + 1} trên ${_pages.length}',
                        ),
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
                        child: Text(
                          context.tr(last ? 'Đăng ký / Đăng nhập' : 'Tiếp tục'),
                        ),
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

/// Cho phép đăng ký, đăng nhập hoặc khám phá trước với quyền khách.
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
                Text(
                  context.tr('Chào mừng đến với BreathCare'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    color: BreathCareColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'Tạo tài khoản để lưu kết quả và theo dõi việc chăm sóc của bạn.',
                  ),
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
                  child: Text(context.tr('Đăng ký')),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const ValueKey('welcome-sign-in'),
                  onPressed: _busy ? null : () => _open(widget.onSignIn),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: Text(context.tr('Đăng nhập')),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy ? null : () => _open(widget.onExplore),
                  child: Text(context.tr('Khám phá trước')),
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
