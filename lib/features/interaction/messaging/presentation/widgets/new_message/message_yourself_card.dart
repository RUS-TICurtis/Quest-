import 'package:quest/core/widgets/app_avatar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class MessageYourselfCard extends StatelessWidget {
  final String? userName;
  final String? avatarUrl;

  const MessageYourselfCard({
    super.key,
    this.userName,
    this.avatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentUser = Supabase.instance.client.auth.currentUser;
    final displayName = (userName != null && userName!.trim().isNotEmpty)
        ? userName!.trim()
        : 'You';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.border.withValues(alpha: 0.6),
        ),
      ),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: (avatarUrl != null && avatarUrl!.isNotEmpty)
            ? CircleAvatar(
                radius: 20,
                backgroundImage: AppAvatar.cachedImageProvider(avatarUrl!),
              )
            : Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.questBlue.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.bookmark,
                    color: colors.questBlue, size: 20),
              ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: colors.questBlue.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'You',
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          'Message yourself • Notes & drafts',
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 13,
          ),
        ),
        onTap: () {
          HapticFeedback.lightImpact();
          if (currentUser != null) {
            context.push('/connect/${currentUser.id}');
          } else {
            context.push('/connect/saved_messages');
          }
        },
      ),
    ),
  );
  }
}
