import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/language.dart';
import '../theme/breath_care_theme.dart';

class GuidedTourStep {
  const GuidedTourStep({
    required this.target,
    required this.title,
    required this.description,
  });

  final GlobalKey target;
  final String title;
  final String description;
}

/// Trong lúc hướng dẫn, chạm nút được tô sáng chỉ chuyển sang bước tiếp.
class GuidedTourOverlay extends StatelessWidget {
  const GuidedTourOverlay({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.targetRect,
    required this.onNext,
    required this.onPrevious,
    required this.onClose,
  });

  final GuidedTourStep step;
  final int index;
  final int total;
  final Rect? targetRect;
  final VoidCallback onNext;
  final VoidCallback? onPrevious;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        onClose();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: context.tr('Hướng dẫn sử dụng'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Offset.zero & constraints.biggest;
          final padding = MediaQuery.paddingOf(context);
          final visible = Rect.fromLTRB(
            8,
            padding.top + 8,
            viewport.right - 8,
            viewport.bottom - padding.bottom - 8,
          );
          final raw = targetRect?.inflate(6).intersect(visible);
          final hole = raw == null || raw.isEmpty ? null : raw;
          final below =
              hole == null ||
              visible.bottom - hole.bottom >= hole.top - visible.top;
          final width = math.min(440.0, viewport.width - 32);
          final left = ((hole?.center.dx ?? viewport.center.dx) - width / 2)
              .clamp(16.0, viewport.width - width - 16);
          const gap = 26.0;
          final edge = hole == null
              ? visible.top + 24
              : below
              ? hole.bottom + gap
              : hole.top - gap;
          final available = hole == null
              ? visible.height - 48
              : below
              ? visible.bottom - edge
              : edge - visible.top;
          return Stack(
            children: [
              const Positioned.fill(
                child: ModalBarrier(
                  dismissible: false,
                  color: Colors.transparent,
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipPath(
                    clipper: _OutsideSpotlightClipper(hole),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                      child: const ColoredBox(color: Color(0xc4000000)),
                    ),
                  ),
                ),
              ),
              if (hole != null) ...[
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _TourPointerPainter(
                        hole,
                        Offset(left + width / 2, edge),
                        below,
                      ),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: hole,
                  child: Semantics(
                    button: true,
                    label: context.tr('Tiếp tục hướng dẫn: ${step.title}'),
                    child: GestureDetector(
                      key: const ValueKey('guide-highlight'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onNext,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ],
              Positioned(
                left: left,
                width: width,
                top: below ? edge : null,
                bottom: below ? null : viewport.bottom - edge,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(100.0, available),
                  ),
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(18),
                    color: BreathCareColors.surface,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              key: ValueKey('guide-text-$index'),
                              primary: false,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    context.tr('Bước ${index + 1}/$total'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: BreathCareColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Semantics(
                                    liveRegion: true,
                                    header: true,
                                    child: Text(
                                      context.tr(step.title),
                                      key: const ValueKey('guide-step-title'),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: BreathCareColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    context.tr(step.description),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.45,
                                      color: BreathCareColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              IconButton.outlined(
                                onPressed: onClose,
                                tooltip: context.tr('Bỏ qua hướng dẫn'),
                                icon: const Icon(Icons.close),
                              ),
                              const SizedBox(width: 8),
                              if (onPrevious != null) ...[
                                IconButton.outlined(
                                  tooltip: context.tr('Bước trước'),
                                  onPressed: onPrevious,
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: FilledButton(
                                  key: const ValueKey('guide-next'),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: hole == null ? null : onNext,
                                  child: Text(
                                    context.tr(
                                      index == total - 1 ? 'Xong' : 'Tiếp',
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _OutsideSpotlightClipper extends CustomClipper<Path> {
  const _OutsideSpotlightClipper(this.hole);
  final Rect? hole;

  @override
  Path getClip(Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (hole != null) {
      path.addRRect(RRect.fromRectAndRadius(hole!, const Radius.circular(14)));
    }
    return path;
  }

  @override
  bool shouldReclip(_OutsideSpotlightClipper oldClipper) =>
      oldClipper.hole != hole;
}

class _TourPointerPainter extends CustomPainter {
  const _TourPointerPainter(this.hole, this.cardAnchor, this.below);
  final Rect hole;
  final Offset cardAnchor;
  final bool below;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(hole, const Radius.circular(14)),
      outline,
    );
    final tip = Offset(hole.center.dx, below ? hole.bottom + 3 : hole.top - 3);
    final tail = Offset(cardAnchor.dx, cardAnchor.dy + (below ? -2 : 2));
    canvas.drawLine(tail, tip, outline);
    final direction = below ? 1.0 : -1.0;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx - 6, tip.dy + direction * 7)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx + 6, tip.dy + direction * 7),
      outline,
    );
  }

  @override
  bool shouldRepaint(_TourPointerPainter oldDelegate) =>
      hole != oldDelegate.hole ||
      cardAnchor != oldDelegate.cardAnchor ||
      below != oldDelegate.below;
}
