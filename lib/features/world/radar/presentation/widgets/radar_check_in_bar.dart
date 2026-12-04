import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';

class RadarCheckInBar extends StatelessWidget {
  final HubLocation hub;
  final bool isCheckedIn;
  final VoidCallback onToggleCheckIn;

  const RadarCheckInBar({
    super.key,
    required this.hub,
    required this.isCheckedIn,
    required this.onToggleCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hub.address,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(LucideIcons.zap, color: AppColors.gold, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '+${hub.xpBonus} XP Verified Check-in Bonus',
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${hub.activeMembersCount} here now',
                  style: const TextStyle(
                    color: AppColors.textPrimary70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isCheckedIn
                    ? AppColors.crimson.withValues(alpha: 0.2)
                    : AppColors.emerald,
                foregroundColor: isCheckedIn
                    ? AppColors.crimson
                    : AppColors.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: isCheckedIn
                      ? const BorderSide(color: AppColors.crimson)
                      : BorderSide.none,
                ),
              ),
              icon: Icon(isCheckedIn ? LucideIcons.logOut : LucideIcons.badgeCheck, size: 20),
              label: Text(
                isCheckedIn
                    ? 'Leave & Check Out'
                    : 'Check In To Physical Venue',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleCheckIn();
              },
            ),
          ),
        ],
      ),
    );
  }
}
