enum DesktopPermissionType { camera, microphone, location, notifications }

bool get isDesktopPlatform => false;

Future<void> openDesktopPrivacySettings(DesktopPermissionType type) async {}
