import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String?> savePendingAvatarBytes(Uint8List bytes) async {
  final dir = await getApplicationSupportDirectory();
  final avatarDir = Directory('${dir.path}${Platform.pathSeparator}avatars');
  if (!await avatarDir.exists()) {
    await avatarDir.create(recursive: true);
  }
  final file = File(
    '${avatarDir.path}${Platform.pathSeparator}avatar_${DateTime.now().millisecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Uint8List?> readPendingAvatarBytes(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> deletePendingAvatarFile(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}
