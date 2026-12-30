import 'package:flutter/services.dart';

/// Kênh chung của IQA, bộ mã hóa TinyViT và hai đầu phân đoạn trên Android.
abstract final class LiteRtRuntime {
  static const channel = MethodChannel('com.example.mobileapp/litert_runtime');
  static const encoderSize = 1024;
}
