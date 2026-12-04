import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class EditStickerDrawer extends StatelessWidget {
  final ValueChanged<String> onStickerSelected;

  const EditStickerDrawer({
    super.key,
    required this.onStickerSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<String> onSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => EditStickerDrawer(onStickerSelected: onSelected),
    );
  }

  static const List<String> _popularStickers = [
    '🔥', '🚀', '⚡', '🏆', '✨', '💯', '👑', '🎯',
    '🎉', '💎', '🦾', '⚔️', '🛡️', '👾', '🌟', '💥',
    '💪', '🧠', '🧗', '🥊', '🥋', '🚴', '🏃', '🕹️',
    '🍿', '🎬', '🎧', '🎸', '🎨', '📝', '🗺️', '🧭',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      height: 360,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colors.textMuted.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Icon(LucideIcons.smile,
                    color: colors.questBlue, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Add Stickers & Emojis',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border.withValues(alpha: 0.5)),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: _popularStickers.length,
              itemBuilder: (context, index) {
                final sticker = _popularStickers[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                    onStickerSelected(sticker);
                  },
                  child: Center(
                    child: Text(
                      sticker,
                      style: const TextStyle(fontSize: 30),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
