import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import 'components/xac_thuc.dart';
import 'theme/giao_dien_chung.dart';

class BreathCarePasswordHelpScreen extends StatelessWidget {
  const BreathCarePasswordHelpScreen({super.key});

  @override
  Widget build(BuildContext context) => AuthLayout(
    title: 'Quên mật khẩu',
    children: [
      Text(
        context.tr(
          'Tài khoản được lưu trên thiết bị này. BreathCare chưa hỗ trợ gửi mã hoặc liên kết đặt lại mật khẩu.',
        ),
        style: const TextStyle(
          color: BreathCareColors.textSecondary,
          fontSize: 15,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 24),
      DecoratedBox(
        decoration: BoxDecoration(
          color: BreathCareColors.primaryTint,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: BreathCareColors.borderStrong),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.key_rounded, color: BreathCareColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Kiểm tra mật khẩu đã lưu'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Mở trình quản lý mật khẩu trên thiết bị và tìm BreathCare. Khi đăng nhập, hãy dùng đúng email hoặc số điện thoại đã đăng ký.',
                      ),
                      style: const TextStyle(
                        color: BreathCareColors.textSecondary,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      AuthPrimaryButton(
        label: 'Quay lại đăng nhập',
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}
