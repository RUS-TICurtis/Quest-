import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class ChatAttachmentSheet extends StatelessWidget {
  final VoidCallback onPickGallery;
  final VoidCallback onSendFile;
  final VoidCallback onCreatePoll;
  final VoidCallback onSendLocation;
  final VoidCallback onSendContact;

  const ChatAttachmentSheet({
    super.key,
    required this.onPickGallery,
    required this.onSendFile,
    required this.onCreatePoll,
    required this.onSendLocation,
    required this.onSendContact,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onPickGallery,
    required VoidCallback onSendFile,
    required VoidCallback onCreatePoll,
    required VoidCallback onSendLocation,
    required VoidCallback onSendContact,
  }) {
    HapticFeedback.lightImpact();
    final colors = context.colors;
    return showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ChatAttachmentSheet(
        onPickGallery: () {
          Navigator.pop(ctx);
          onPickGallery();
        },
        onSendFile: () {
          Navigator.pop(ctx);
          onSendFile();
        },
        onCreatePoll: () {
          Navigator.pop(ctx);
          onCreatePoll();
        },
        onSendLocation: () {
          Navigator.pop(ctx);
          onSendLocation();
        },
        onSendContact: () {
          Navigator.pop(ctx);
          onSendContact();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textMuted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildOption(
                  icon: LucideIcons.images,
                  color: colors.questBlue,
                  label: 'Gallery',
                  onTap: onPickGallery,
                ),
                _buildOption(
                  icon: LucideIcons.file,
                  color: AppColors.emerald,
                  label: 'File',
                  onTap: onSendFile,
                ),
                _buildOption(
                  icon: LucideIcons.barChart2,
                  color: AppColors.gold,
                  label: 'Poll',
                  onTap: onCreatePoll,
                ),
                _buildOption(
                  icon: LucideIcons.mapPin,
                  color: AppColors.coral,
                  label: 'Location',
                  onTap: onSendLocation,
                ),
                _buildOption(
                  icon: LucideIcons.user,
                  color: const Color(0xFFAF52DE),
                  label: 'Contact',
                  onTap: onSendContact,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
