import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';

Future<Uint8List?> pickProfilePhoto() async {
  final file = await openFile(acceptedTypeGroups: const [
    XTypeGroup(
      label: 'Photos',
      extensions: ['jpg', 'jpeg', 'png', 'webp'],
      mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
    ),
  ]);
  if (file == null) return null;
  if (await file.length() > 8 * 1024 * 1024) {
    throw const FormatException('Profile photo exceeds 8 MiB');
  }

  final buffer =
      await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      if (width <= 256 && height <= 256) return const ui.TargetImageSize();
      return width >= height
          ? const ui.TargetImageSize(width: 256)
          : const ui.TargetImageSize(height: 256);
    },
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) {
        throw const FormatException('Photo could not be encoded');
      }
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
