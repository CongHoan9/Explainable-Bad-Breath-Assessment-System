import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme/breath_care_theme.dart';

/// Custom lightweight vector icons matching the Lucide icon styles from BreathCare.
enum BreathCareIconType {
  menu,
  bell,
  userRound,
  arrowRight,
  camera,
  listChecks,
  chartColumns,
  history,
  chevronRight,
  stethoscope,
  scanLine,
  house,
  tongueScraper,
}

class BreathCareIcon extends StatelessWidget {
  final BreathCareIconType type;
  final Color color;
  final double size;
  final double strokeWidth;

  const BreathCareIcon(
    this.type, {
    super.key,
    this.color = BreathCareColors.primary,
    this.size = 20.0,
    this.strokeWidth = 1.8,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BreathCareIconPainter(
        type: type,
        color: color,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

class _BreathCareIconPainter extends CustomPainter {
  final BreathCareIconType type;
  final Color color;
  final double strokeWidth;

  const _BreathCareIconPainter({
    required this.type,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (type) {
      case BreathCareIconType.tongueScraper:
        canvas.drawOval(Rect.fromLTWH(5 * s, 2 * s, 14 * s, 9 * s), paint);
        canvas.drawLine(Offset(12 * s, 11 * s), Offset(12 * s, 21 * s), paint);
        canvas.drawLine(Offset(10 * s, 21 * s), Offset(14 * s, 21 * s), paint);
        break;
      case BreathCareIconType.menu:
        canvas.drawLine(Offset(4 * s, 6 * s), Offset(20 * s, 6 * s), paint);
        canvas.drawLine(Offset(4 * s, 12 * s), Offset(20 * s, 12 * s), paint);
        canvas.drawLine(Offset(4 * s, 18 * s), Offset(20 * s, 18 * s), paint);
        break;

      case BreathCareIconType.bell:
        final path = Path()
          ..moveTo(6 * s, 8 * s)
          ..cubicTo(6 * s, 4.7 * s, 8.7 * s, 2 * s, 12 * s, 2 * s)
          ..cubicTo(15.3 * s, 2 * s, 18 * s, 4.7 * s, 18 * s, 8 * s)
          ..cubicTo(18 * s, 13 * s, 20 * s, 15 * s, 20 * s, 17 * s)
          ..lineTo(4 * s, 17 * s)
          ..cubicTo(4 * s, 15 * s, 6 * s, 13 * s, 6 * s, 8 * s)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawArc(
          Rect.fromLTWH(10 * s, 17 * s, 4 * s, 4 * s),
          0,
          math.pi,
          false,
          paint,
        );
        break;

      case BreathCareIconType.userRound:
        canvas.drawCircle(Offset(12 * s, 8 * s), 4 * s, paint);
        canvas.drawArc(
          Rect.fromLTWH(4 * s, 14 * s, 16 * s, 12 * s),
          math.pi,
          math.pi,
          false,
          paint,
        );
        break;

      case BreathCareIconType.arrowRight:
        canvas.drawLine(Offset(5 * s, 12 * s), Offset(19 * s, 12 * s), paint);
        final tip = Path()
          ..moveTo(12 * s, 5 * s)
          ..lineTo(19 * s, 12 * s)
          ..lineTo(12 * s, 19 * s);
        canvas.drawPath(tip, paint);
        break;

      case BreathCareIconType.camera:
        final body = Path()
          ..moveTo(14.5 * s, 4 * s)
          ..lineTo(16.5 * s, 7 * s)
          ..lineTo(20 * s, 7 * s)
          ..arcTo(
            Rect.fromLTWH(18 * s, 7 * s, 4 * s, 4 * s),
            -math.pi / 2,
            math.pi / 2,
            false,
          )
          ..lineTo(22 * s, 19 * s)
          ..arcTo(
            Rect.fromLTWH(18 * s, 17 * s, 4 * s, 4 * s),
            0,
            math.pi / 2,
            false,
          )
          ..lineTo(4 * s, 21 * s)
          ..arcTo(
            Rect.fromLTWH(2 * s, 17 * s, 4 * s, 4 * s),
            math.pi / 2,
            math.pi / 2,
            false,
          )
          ..lineTo(2 * s, 9 * s)
          ..arcTo(
            Rect.fromLTWH(2 * s, 7 * s, 4 * s, 4 * s),
            math.pi,
            math.pi / 2,
            false,
          )
          ..lineTo(7.5 * s, 7 * s)
          ..lineTo(9.5 * s, 4 * s)
          ..close();
        canvas.drawPath(body, paint);
        canvas.drawCircle(Offset(12 * s, 13.5 * s), 3.5 * s, paint);
        break;

      case BreathCareIconType.listChecks:
        for (final y in const <double>[6.0, 13.0, 20.0]) {
          final ck = Path()
            ..moveTo(3 * s, y * s)
            ..lineTo(5 * s, (y + 2) * s)
            ..lineTo(8 * s, (y - 2) * s);
          canvas.drawPath(ck, paint);
          canvas.drawLine(Offset(12 * s, y * s), Offset(21 * s, y * s), paint);
        }
        break;

      case BreathCareIconType.chartColumns:
        canvas.drawLine(Offset(6 * s, 20 * s), Offset(6 * s, 12 * s), paint);
        canvas.drawLine(Offset(12 * s, 20 * s), Offset(12 * s, 5 * s), paint);
        canvas.drawLine(Offset(18 * s, 20 * s), Offset(18 * s, 9 * s), paint);
        break;

      case BreathCareIconType.history:
        canvas.drawArc(
          Rect.fromLTWH(3.5 * s, 3.5 * s, 17 * s, 17 * s),
          120 * math.pi / 180,
          310 * math.pi / 180,
          false,
          paint,
        );
        final tip = Path()
          ..moveTo(2.5 * s, 6 * s)
          ..lineTo(3.5 * s, 11 * s)
          ..lineTo(8.5 * s, 10 * s);
        canvas.drawPath(tip, paint);
        canvas.drawLine(Offset(12 * s, 7.5 * s), Offset(12 * s, 12 * s), paint);
        canvas.drawLine(
          Offset(12 * s, 12 * s),
          Offset(15.5 * s, 14 * s),
          paint,
        );
        break;

      case BreathCareIconType.chevronRight:
        final path = Path()
          ..moveTo(9 * s, 18 * s)
          ..lineTo(15 * s, 12 * s)
          ..lineTo(9 * s, 6 * s);
        canvas.drawPath(path, paint);
        break;

      case BreathCareIconType.stethoscope:
        final uPath = Path()
          ..moveTo(5 * s, 3 * s)
          ..lineTo(5 * s, 9 * s)
          ..cubicTo(5 * s, 13.5 * s, 11 * s, 13.5 * s, 11 * s, 9 * s)
          ..lineTo(11 * s, 3 * s);
        canvas.drawPath(uPath, paint);
        final wire = Path()
          ..moveTo(8 * s, 12.8 * s)
          ..lineTo(8 * s, 15 * s)
          ..cubicTo(8 * s, 19 * s, 16 * s, 19 * s, 16 * s, 15 * s)
          ..lineTo(16 * s, 10 * s);
        canvas.drawPath(wire, paint);
        canvas.drawCircle(Offset(16 * s, 8 * s), 2.5 * s, paint);
        break;

      case BreathCareIconType.scanLine:
        final corners = Path()
          ..moveTo(3 * s, 8 * s)
          ..lineTo(3 * s, 5 * s)
          ..lineTo(8 * s, 5 * s)
          ..moveTo(16 * s, 5 * s)
          ..lineTo(21 * s, 5 * s)
          ..lineTo(21 * s, 8 * s)
          ..moveTo(3 * s, 16 * s)
          ..lineTo(3 * s, 19 * s)
          ..lineTo(8 * s, 19 * s)
          ..moveTo(16 * s, 19 * s)
          ..lineTo(21 * s, 19 * s)
          ..lineTo(21 * s, 16 * s);
        canvas.drawPath(corners, paint);
        canvas.drawLine(Offset(5 * s, 12 * s), Offset(19 * s, 12 * s), paint);
        break;

      case BreathCareIconType.house:
        final path = Path()
          ..moveTo(3 * s, 10 * s)
          ..lineTo(12 * s, 3 * s)
          ..lineTo(21 * s, 10 * s)
          ..lineTo(21 * s, 20 * s)
          ..arcTo(
            Rect.fromLTWH(18 * s, 18 * s, 3 * s, 3 * s),
            0,
            math.pi / 2,
            false,
          )
          ..lineTo(15 * s, 21 * s)
          ..lineTo(15 * s, 14 * s)
          ..lineTo(9 * s, 14 * s)
          ..lineTo(9 * s, 21 * s)
          ..lineTo(5 * s, 21 * s)
          ..arcTo(
            Rect.fromLTWH(3 * s, 18 * s, 3 * s, 3 * s),
            math.pi / 2,
            math.pi / 2,
            false,
          )
          ..close();
        canvas.drawPath(path, paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _BreathCareIconPainter oldDelegate) =>
      oldDelegate.type != type ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}
