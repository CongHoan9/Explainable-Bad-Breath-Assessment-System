import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/breath_care_theme.dart';

/// Kết quả trả về khi hoàn tất phiên bộ đếm giờ chải răng & chải lưỡi.
class BrushingTimerResult {
  final int elapsedSeconds;
  final int targetSeconds;
  final bool completedFullTarget;

  const BrushingTimerResult({
    required this.elapsedSeconds,
    required this.targetSeconds,
    required this.completedFullTarget,
  });
}

/// =========================================================================
/// BỘ ĐẾM GIỜ CHẢI RĂNG & CHẢI LƯỠI HƯỚNG DẪN THEO VÙNG (INTERACTIVE TIMER)
/// =========================================================================
/// Hỗ trợ tính năng "tăng thời gian chải răng" (2 phút -> 2p30 -> 3 phút) và
/// tự động ghi nhận thời lượng thực tế vào bảng `care_activity_logs` (SQLite).
class BrushingTimerDialog extends StatefulWidget {
  final int initialTargetSeconds;

  const BrushingTimerDialog({super.key, this.initialTargetSeconds = 120});

  static Future<BrushingTimerResult?> show(
    BuildContext context, {
    int initialTargetSeconds = 120,
  }) {
    return showDialog<BrushingTimerResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          BrushingTimerDialog(initialTargetSeconds: initialTargetSeconds),
    );
  }

  @override
  State<BrushingTimerDialog> createState() => _BrushingTimerDialogState();
}

class _BrushingTimerDialogState extends State<BrushingTimerDialog> {
  static const List<int> _presetDurations = <int>[120, 150, 180];

  late int _targetSeconds;
  int _elapsedSeconds = 0;
  bool _isRunning = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _targetSeconds = widget.initialTargetSeconds.clamp(60, 300);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggleStartPause() {
    if (_isRunning) {
      _timer?.cancel();
      setState(() => _isRunning = false);
      return;
    }

    setState(() => _isRunning = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _elapsedSeconds++;
        if (_elapsedSeconds >= _targetSeconds) {
          _isRunning = false;
          timer.cancel();
        }
      });
    });
  }

  void _selectDuration(int sec) {
    if (_isRunning) return;
    setState(() {
      _targetSeconds = sec;
      if (_elapsedSeconds > _targetSeconds) {
        _elapsedSeconds = 0;
      }
    });
  }

  String _formatClock(int totalSec) {
    final safe = totalSec < 0 ? 0 : totalSec;
    final mm = (safe ~/ 60).toString().padLeft(2, '0');
    final ss = (safe % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String get _currentPhaseLabel {
    final ratio = _targetSeconds > 0 ? _elapsedSeconds / _targetSeconds : 0.0;
    if (ratio >= 1.0) {
      return 'Hoàn thành xuất sắc! Đừng quên súc miệng với nước sạch.';
    }
    if (ratio < 0.22) {
      return 'Giai đoạn 1/5: Chải mặt ngoài & trong hàm trên bên phải';
    }
    if (ratio < 0.44) {
      return 'Giai đoạn 2/5: Chải mặt ngoài & trong hàm trên bên trái';
    }
    if (ratio < 0.66) {
      return 'Giai đoạn 3/5: Chải mặt ngoài & trong hàm dưới bên trái';
    }
    if (ratio < 0.85) {
      return 'Giai đoạn 4/5: Chải mặt ngoài & trong hàm dưới bên phải';
    }
    return 'Giai đoạn 5/5: Chải lưỡi nhẹ nhàng 3 đợt từ cuống ra đầu lưỡi';
  }

  @override
  Widget build(BuildContext context) {
    final remaining = (_targetSeconds - _elapsedSeconds).clamp(
      0,
      _targetSeconds,
    );
    final progress = _targetSeconds > 0
        ? (_elapsedSeconds / _targetSeconds).clamp(0.0, 1.0)
        : 0.0;
    final isDone = _elapsedSeconds >= _targetSeconds;

    return AlertDialog(
      backgroundColor: BreathCareColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(
            Icons.timer_outlined,
            color: BreathCareColors.primaryDark,
            size: 22,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Bộ đếm giờ chải răng & lưỡi',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Chọn thời lượng mục tiêu (2p / 2p30 / 3p)
            Row(
              children: [
                for (var i = 0; i < _presetDurations.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: InkWell(
                      onTap: () => _selectDuration(_presetDurations[i]),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _targetSeconds == _presetDurations[i]
                              ? BreathCareColors.primary
                              : BreathCareColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _targetSeconds == _presetDurations[i]
                                ? BreathCareColors.primary
                                : BreathCareColors.border,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _presetDurations[i] == 120
                              ? '2 phút'
                              : (_presetDurations[i] == 150
                                    ? '2p 30s'
                                    : '3 phút'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _targetSeconds == _presetDurations[i]
                                ? Colors.white
                                : BreathCareColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: 144,
              height: 144,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 144,
                    height: 144,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 9,
                      color: isDone
                          ? BreathCareColors.level0
                          : BreathCareColors.primary,
                      backgroundColor: BreathCareColors.primaryTint,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatClock(remaining),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.textPrimary,
                        ),
                      ),
                      Text(
                        isDone ? 'Hoàn thành' : 'Còn lại',
                        style: const TextStyle(
                          fontSize: 11,
                          color: BreathCareColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: BreathCareColors.primaryTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _currentPhaseLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: BreathCareColors.primaryDark,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _timer?.cancel();
            Navigator.of(context).pop();
          },
          child: const Text(
            'Đóng',
            style: TextStyle(color: BreathCareColors.textSecondary),
          ),
        ),
        if (!isDone)
          TextButton(
            onPressed: _toggleStartPause,
            child: Text(
              _isRunning
                  ? 'Tạm dừng'
                  : (_elapsedSeconds > 0 ? 'Tiếp tục' : 'Bắt đầu'),
              style: const TextStyle(
                color: BreathCareColors.primaryDark,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        if (_elapsedSeconds > 0 || isDone)
          TextButton(
            onPressed: () {
              _timer?.cancel();
              Navigator.of(context).pop(
                BrushingTimerResult(
                  elapsedSeconds: _elapsedSeconds > 0
                      ? _elapsedSeconds
                      : _targetSeconds,
                  targetSeconds: _targetSeconds,
                  completedFullTarget: isDone,
                ),
              );
            },
            child: const Text(
              'Lưu kết quả',
              style: TextStyle(
                color: BreathCareColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }
}
