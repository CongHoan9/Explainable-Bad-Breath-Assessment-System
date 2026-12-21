import 'package:material_ui/material_ui.dart';

/// Hiện dần màn hình mới nếu thiết bị cho phép hiệu ứng chuyển động.
class ScreenEntrance extends StatelessWidget {
  const ScreenEntrance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, progress, child) => IgnorePointer(
        ignoring: progress == 0,
        child: Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - progress)),
            child: child,
          ),
        ),
      ),
    );
  }
}
