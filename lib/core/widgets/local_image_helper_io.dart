import 'dart:io';

import 'package:flutter/widgets.dart';

String _normalizePath(String path) {
  final trimmed = path.trim();
  if (trimmed.startsWith('file://')) {
    return Uri.parse(trimmed).toFilePath();
  }
  return trimmed;
}

ImageProvider? createLocalImageProvider(String path) {
  return FileImage(File(_normalizePath(path)));
}

Widget? buildLocalImageWidget(
  String path, {
  Key? key,
  required double width,
  required double height,
  required BoxFit fit,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  return Image.file(
    File(_normalizePath(path)),
    key: key,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: errorBuilder,
  );
}

Future<void> evictLocalImageProvider(String path) async {
  try {
    await FileImage(File(_normalizePath(path))).evict();
  } catch (_) {}
}
