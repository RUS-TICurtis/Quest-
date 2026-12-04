import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';

class DateSeparatorChip extends StatelessWidget {
  final String text;

  const DateSeparatorChip({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: context.colors.card.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: context.colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class BubbleContainer extends StatelessWidget {
  final bool isMe;
  final MessageGroupPosition position;
  final Widget child;
  final List<BubbleReaction> reactions;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;

  const BubbleContainer({
    super.key,
    required this.isMe,
    required this.position,
    required this.child,
    this.reactions = const [],
    this.onReactionTap,
    this.onLongPress,
    this.onTap,
  });

  BorderRadius _getBorderRadius() {
    const double radiusLarge = 18.0;
    const double radiusSmall = 4.0;

    if (isMe) {
      switch (position) {
        case MessageGroupPosition.alone:
          return BorderRadius.circular(radiusLarge);
        case MessageGroupPosition.first:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusSmall),
          );
        case MessageGroupPosition.middle:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusSmall),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusSmall),
          );
        case MessageGroupPosition.last:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusSmall),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusLarge),
          );
      }
    } else {
      switch (position) {
        case MessageGroupPosition.alone:
          return BorderRadius.circular(radiusLarge);
        case MessageGroupPosition.first:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusSmall),
            bottomRight: Radius.circular(radiusLarge),
          );
        case MessageGroupPosition.middle:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusSmall),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusSmall),
            bottomRight: Radius.circular(radiusLarge),
          );
        case MessageGroupPosition.last:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusSmall),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusLarge),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = isMe
        ? context.colors.questBlue.withValues(alpha: 0.9)
        : context.colors.card;

    return Padding(
      padding: EdgeInsets.only(
        top: position == MessageGroupPosition.first || position == MessageGroupPosition.alone ? 6 : 2,
        bottom: position == MessageGroupPosition.last || position == MessageGroupPosition.alone ? 6 : 2,
        left: isMe ? 48 : 8,
        right: isMe ? 8 : 48,
      ),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: _getBorderRadius(),
              ),
              child: child,
            ),
          ),
          if (reactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: reactions.map((r) {
                  return GestureDetector(
                    onTap: () => onReactionTap?.call(r.emoji),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.colors.questBlue.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '${r.emoji} ${r.count}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class BubbleMetaRow extends StatelessWidget {
  final String time;
  final bool isMe;
  final MessageStatus? status;

  const BubbleMetaRow({
    super.key,
    required this.time,
    required this.isMe,
    this.status,
  });

  @override
  Widget build(BuildContext context) {
    final onlineColor = isMe ? Colors.white : context.colors.questBlue;
    final badgeColor = onlineColor;
    final badgeBg = isMe
        ? Colors.white.withValues(alpha: 0.18)
        : context.colors.questBlue.withValues(alpha: 0.14);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          margin: const EdgeInsets.only(right: 5),
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.zap,
                size: 9,
                color: badgeColor,
              ),
              const SizedBox(width: 2.5),
              Text(
                'Online',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
        Text(
          time,
          style: TextStyle(
            fontSize: 10,
            color: isMe
                ? Colors.white.withValues(alpha: 0.7)
                : context.colors.textMuted,
          ),
        ),
        if (isMe && status != null) ...[
          const SizedBox(width: 3.5),
          Icon(
            status == MessageStatus.read
                ? LucideIcons.checkCheck
                : status == MessageStatus.delivered
                    ? LucideIcons.checkCheck
                    : status == MessageStatus.sent
                        ? LucideIcons.check
                        : status == MessageStatus.pending
                            ? LucideIcons.clock
                            : LucideIcons.circleAlert,
            size: 13,
            color: status == MessageStatus.read
                ? context.colors.skyBlue
                : Colors.white.withValues(alpha: 0.7),
          ),
        ],
      ],
    );
  }
}
