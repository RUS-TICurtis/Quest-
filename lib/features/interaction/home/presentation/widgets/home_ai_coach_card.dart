import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';

/// Dynamic Cortex AI Coach card on HomeScreen reflecting active quests & streak.
class HomeAiCoachCard extends StatelessWidget {
  final UserState userState;

  const HomeAiCoachCard({super.key, required this.userState});

  @override
  Widget build(BuildContext context) {
    final pendingQuests =
        userState.dailyQuests.where((q) => !q.isCompleted).toList();
    final String headline;
    final String subtitle;

    if (pendingQuests.isNotEmpty) {
      final next = pendingQuests.first;
      headline = 'Next move: ${next.title}';
      subtitle =
          'Worth +${next.xp} XP • ${pendingQuests.length} quest${pendingQuests.length == 1 ? '' : 's'} remaining today.';
    } else if (userState.streak > 0) {
      headline = '${userState.streak}-day streak active!';
      subtitle =
          'Ask Cortex for a custom challenge or nearby community to keep momentum.';
    } else {
      headline = 'Not sure where to start?';
      subtitle = 'Ask Cortex AI Guide what to tackle next.';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              context.colors.skyBlue.withValues(alpha: 0.12),
              context.colors.auroraPurple.withValues(alpha: 0.08),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: context.colors.skyBlue.withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.lightbulb,
                      color: context.colors.skyBlue,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'CORTEX AI GUIDE',
                      style: TextStyle(
                        color: context.colors.skyBlue,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/connect/ai_coach');
                  },
                  child: Text(
                    'Ask Guide →',
                    style: TextStyle(
                      color: context.colors.skyBlue,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              headline,
              style: TextStyle(
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(
                color: context.colors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.skyBlue,
                foregroundColor: context.colors.background,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push('/connect/ai_coach');
              },
              child: const Text(
                'Open Guide',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
