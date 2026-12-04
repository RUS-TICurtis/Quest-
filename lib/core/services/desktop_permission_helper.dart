import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

import 'desktop_permission_helper_stub.dart'
    if (dart.library.io) 'desktop_permission_helper_io.dart';

export 'desktop_permission_helper_stub.dart'
    if (dart.library.io) 'desktop_permission_helper_io.dart'
    show DesktopPermissionType;

/// Prompts desktop users with clear permission dialogs and direct links
/// to OS privacy settings (Windows Settings / macOS System Settings).
class DesktopPermissionHelper {
  static bool get isDesktop => isDesktopPlatform;

  static Future<void> showPermissionDialog(
    BuildContext context, {
    required DesktopPermissionType type,
    String? title,
    String? message,
    String? fallbackLabel,
    VoidCallback? onFallbackAction,
  }) async {
    if (!context.mounted) return;
    HapticFeedback.selectionClick();

    final colors = context.colors;
    final defaultTitle = switch (type) {
      DesktopPermissionType.camera => 'Camera Access on Desktop',
      DesktopPermissionType.microphone => 'Microphone Access on Desktop',
      DesktopPermissionType.location => 'Location Access on Desktop',
      DesktopPermissionType.notifications => 'Notification Access on Desktop',
    };
    final defaultMessage = switch (type) {
      DesktopPermissionType.camera =>
        'Quest needs camera permission in your system settings to capture photos or video here. You can open System Settings to grant access, or pick a file from your computer instead.',
      DesktopPermissionType.microphone =>
        'Quest needs microphone access in your system settings to record voice notes or join calls.',
      DesktopPermissionType.location =>
        'Quest needs location access in your system settings to show nearby events and people on Radar.',
      DesktopPermissionType.notifications =>
        'Enable desktop notifications in your system settings so Quest can alert you when new messages arrive.',
    };
    final icon = switch (type) {
      DesktopPermissionType.camera => LucideIcons.cameraOff,
      DesktopPermissionType.microphone => LucideIcons.micOff,
      DesktopPermissionType.location => LucideIcons.mapPinOff,
      DesktopPermissionType.notifications => LucideIcons.bellOff,
    };

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(icon, color: colors.questBlue, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title ?? defaultTitle,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message ?? defaultMessage,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancel',
              style: TextStyle(color: colors.textMuted),
            ),
          ),
          if (fallbackLabel != null && onFallbackAction != null)
            TextButton(
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                onFallbackAction();
              },
              child: Text(
                fallbackLabel,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.questBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              openDesktopPrivacySettings(type);
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }
}
