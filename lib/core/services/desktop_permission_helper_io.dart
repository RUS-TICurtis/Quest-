import 'dart:io';

enum DesktopPermissionType { camera, microphone, location, notifications }

bool get isDesktopPlatform =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

Future<void> openDesktopPrivacySettings(DesktopPermissionType type) async {
  try {
    if (Platform.isWindows) {
      final uri = switch (type) {
        DesktopPermissionType.camera => 'ms-settings:privacy-webcam',
        DesktopPermissionType.microphone => 'ms-settings:privacy-microphone',
        DesktopPermissionType.location => 'ms-settings:privacy-location',
        DesktopPermissionType.notifications => 'ms-settings:notifications',
      };
      await Process.run('cmd', ['/c', 'start', '', uri]);
    } else if (Platform.isMacOS) {
      final uri = switch (type) {
        DesktopPermissionType.camera =>
          'x-apple.systempreferences:com.apple.preference.security?Privacy_Camera',
        DesktopPermissionType.microphone =>
          'x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone',
        DesktopPermissionType.location =>
          'x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices',
        DesktopPermissionType.notifications =>
          'x-apple.systempreferences:com.apple.preference.notifications',
      };
      await Process.run('open', [uri]);
    }
  } catch (_) {}
}
