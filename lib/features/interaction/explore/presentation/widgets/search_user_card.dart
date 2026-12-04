import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/data/global_search_repository.dart';

class SearchTrustBadge extends StatelessWidget {
  final String level;
  final double score;

  const SearchTrustBadge({
    super.key,
    required this.level,
    required this.score,
  });

  @override
  Widget build(BuildContext context) {
    Color badgeColor;
    switch (level.toLowerCase()) {
      case 'platinum':
        badgeColor = context.colors.skyBlue;
        break;
      case 'gold':
        badgeColor = context.colors.gold;
        break;
      case 'silver':
        badgeColor = Colors.grey.shade400;
        break;
      default:
        badgeColor = context.colors.amber;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: badgeColor.withValues(alpha: 0.4),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.shield, size: 10, color: badgeColor),
          const SizedBox(width: 3),
          Text(
            score.toStringAsFixed(1),
            style: TextStyle(
              color: badgeColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class SearchUserCard extends StatelessWidget {
  final UserSearchResult user;
  final VoidCallback? onDismissKeyboard;

  const SearchUserCard({
    super.key,
    required this.user,
    this.onDismissKeyboard,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.colors.border.withValues(alpha: 0.6),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            onDismissKeyboard?.call();
            context.push('/profile/${user.id}');
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppAvatar(
                  name: user.name.isNotEmpty ? user.name : user.username,
                  avatarUrl: user.avatarUrl,
                  radius: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.name,
                              style: TextStyle(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SearchTrustBadge(
                            level: user.trustLevel,
                            score: user.trustScore,
                          ),
                        ],
                      ),
                      if (user.username != null)
                        Text(
                          '@${user.username}',
                          style: TextStyle(
                            color: context.colors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      if (user.bio != null && user.bio!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            user.bio!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      if (user.archetypes.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 4,
                            children: user.archetypes
                                .take(2)
                                .map((arch) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.colors.auroraPurple
                                            .withValues(alpha: 0.15),
                                        borderRadius:
                                            BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        arch,
                                        style: TextStyle(
                                          color: context.colors.auroraPurple,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                        ),
                    ],
                  ),
                ),
                // Action: Chat Icon
                IconButton(
                  icon: Icon(
                    LucideIcons.messageCircle,
                    color: context.colors.questBlue,
                    size: 22,
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onDismissKeyboard?.call();
                    final encodedName = Uri.encodeComponent(user.name);
                    context.push('/connect/dm/${user.id}?name=$encodedName');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
