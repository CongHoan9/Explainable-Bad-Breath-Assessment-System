import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

Future<Uint8List> readPickedPhoto(XFile photo) async {
  try {
    return await photo.readAsBytes();
  } finally {
    await removePickedPhotoCopy(photo);
  }
}

Future<void> removePickedPhotoCopy(XFile photo) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
  // Trình chọn ảnh trên điện thoại trả về bản sao tạm.
  try {
    await File(photo.path).delete();
  } on FileSystemException {
    // Hệ điều hành có thể đã dọn tệp này.
  }
}

Future<void> discardInterruptedPhotoSelection() async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    final lost = await ImagePicker().retrieveLostData();
    for (final photo in lost.files ?? const <XFile>[]) {
      await removePickedPhotoCopy(photo);
    }
  } catch (_) {
    // Vẫn khởi động ứng dụng nếu không lấy lại được ảnh chọn dở.
  }
}
