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
  // The mobile picker returns a private temporary copy of the selected image.
  try {
    await File(photo.path).delete();
  } on FileSystemException {
    // The OS can clear a temporary file that is already unavailable.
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
    // An interrupted selection should never block a clean startup.
  }
}
