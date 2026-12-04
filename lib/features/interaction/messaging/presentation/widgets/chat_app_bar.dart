import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final ChatThread thread;
  final bool isAi;
  final bool isSearching;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCloseSearch;
  final bool isSelectionMode;
  final Set<String> selectedMessageIds;
  final VoidCallback onCloseSelection;
  final VoidCallback onForwardSelected;
  final VoidCallback onDeleteSelected;
  final VoidCallback onSearchPressed;
  final VoidCallback onCallPressed;
  final VoidCallback onMutePressed;
  final VoidCallback onClearHistoryPressed;
  final VoidCallback onDeleteChatPressed;

  const ChatAppBar({
    super.key,
    required this.thread,
    required this.isAi,
    required this.isSearching,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onCloseSearch,
    required this.isSelectionMode,
    required this.selectedMessageIds,
    required this.onCloseSelection,
    required this.onForwardSelected,
    required this.onDeleteSelected,
    required this.onSearchPressed,
    required this.onCallPressed,
    required this.onMutePressed,
    required this.onClearHistoryPressed,
    required this.onDeleteChatPressed,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primaryColor = colors.questBlue;

    if (isSearching) {
      return AppBar(
        backgroundColor: colors.surface,
        elevation: 1,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: onCloseSearch,
        ),
        title: TextField(
          controller: searchController,
          autofocus: true,
          style: TextStyle(color: colors.textPrimary, fontSize: 16),
          cursorColor: primaryColor,
          decoration: InputDecoration(
            hintText: 'Search in chat...',
            hintStyle: TextStyle(color: colors.textMuted, fontSize: 15),
            border: InputBorder.none,
          ),
          onChanged: onSearchChanged,
        ),
        actions: [
          if (searchQuery.isNotEmpty)
            IconButton(
              icon: Icon(LucideIcons.x, color: colors.textSecondary),
              onPressed: () {
                searchController.clear();
                onSearchChanged('');
              },
            ),
        ],
      );
    }

    if (isSelectionMode) {
      return AppBar(
        backgroundColor: colors.surface,
        elevation: 1,
        leading: IconButton(
          icon: Icon(LucideIcons.x, color: colors.textPrimary),
          onPressed: onCloseSelection,
        ),
        title: Text(
          '${selectedMessageIds.length} selected',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(LucideIcons.forward, color: colors.textPrimary),
            onPressed: onForwardSelected,
          ),
          IconButton(
            icon: const Icon(
              LucideIcons.trash2,
              color: AppColors.crimson,
            ),
            onPressed: onDeleteSelected,
          ),
        ],
      );
    }

    final avatarColor = isAi ? primaryColor : const Color(0xFF6C5CE7);
    String statusSubtitle = 'online';
    if (isAi) {
      statusSubtitle = 'bot';
    } else if (thread.isGroup) {
      statusSubtitle = '${thread.memberCount ?? 120} members';
    } else if (thread.isChannel) {
      statusSubtitle = '${thread.memberCount ?? 1500} subscribers';
    } else if (!thread.isOnline && thread.lastSeenText != null) {
      statusSubtitle = thread.lastSeenText!;
    }

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0.5,
      leadingWidth: 40,
      leading: IconButton(
        padding: const EdgeInsets.only(left: 8),
        icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
        onPressed: () {
          HapticFeedback.lightImpact();
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/connect');
          }
        },
      ),
      title: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          if (isAi) {
            context.push('/connect/ai_coach');
            return;
          }
          if (thread.isGroup || thread.isChannel) {
            return;
          }
          context.push('/profile/${thread.id}');
        },
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: avatarColor.withValues(alpha: 0.25),
                    backgroundImage: thread.avatarUrl != null
                        ? NetworkImage(thread.avatarUrl!)
                        : null,
                    child: thread.avatarUrl == null
                        ? (isAi
                            ? Icon(
                                LucideIcons.sparkles,
                                color: avatarColor,
                                size: 20,
                              )
                            : Text(
                                thread.name.isNotEmpty ? thread.name[0] : 'Q',
                                style: TextStyle(
                                  color: avatarColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ))
                        : null,
                  ),
                  if (thread.isOnline || isAi)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: isAi ? primaryColor : AppColors.emerald,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            thread.name,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isAi || thread.isChannel) ...[
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.badgeCheck,
                            color: primaryColor,
                            size: 14,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      statusSubtitle,
                      style: TextStyle(
                        color: (thread.isOnline || isAi)
                            ? primaryColor
                            : colors.textMuted,
                        fontSize: 12,
                        fontWeight: (thread.isOnline || isAi)
                            ? FontWeight.w500
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(LucideIcons.search, color: colors.textPrimary),
          tooltip: 'Search in chat',
          onPressed: () {
            HapticFeedback.lightImpact();
            onSearchPressed();
          },
        ),
        IconButton(
          icon: Icon(LucideIcons.phone, color: colors.textPrimary),
          tooltip: 'Audio Call',
          onPressed: () {
            HapticFeedback.lightImpact();
            onCallPressed();
          },
        ),
        PopupMenuButton<String>(
          icon: Icon(LucideIcons.ellipsisVertical, color: colors.textPrimary),
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          onSelected: (val) {
            HapticFeedback.lightImpact();
            if (val == 'Mute') {
              onMutePressed();
            } else if (val == 'Clear') {
              onClearHistoryPressed();
            } else if (val == 'Delete') {
              onDeleteChatPressed();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'Mute',
              child: Text(
                thread.isMuted ? 'Unmute notifications' : 'Mute notifications',
                style: TextStyle(color: colors.textPrimary),
              ),
            ),
            PopupMenuItem(
              value: 'Clear',
              child: Text(
                'Clear history',
                style: TextStyle(color: colors.textPrimary),
              ),
            ),
            const PopupMenuItem(
              value: 'Delete',
              child: Text(
                'Delete chat',
                style: TextStyle(color: AppColors.crimson),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
