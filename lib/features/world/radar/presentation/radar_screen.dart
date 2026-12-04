import 'package:quest/core/widgets/app_avatar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/drop_beacon_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_beacon_card.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_check_in_bar.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_member_card.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _sweepController;
  RadarMember? _selectedMember;
  BeaconModel? _selectedBeacon;

  @override
  void initState() {
    super.initState();
    _sweepController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _sweepController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radarStateAsync = ref.watch(radarProvider);
    final radarState = radarStateAsync.value;
    final radarNotifier = ref.read(radarProvider.notifier);

    if (radarState == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.questBlue),
        ),
      );
    }

    final currentHub = radarState.currentSelectedHub;
    final isCheckedIn =
        currentHub != null && radarState.isUserCheckedIn(currentHub.id);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top Navigation & Scan Indicator
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(LucideIcons.arrowLeft, color: AppColors.textPrimary),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/connect');
                      }
                    },
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.emerald,
                              ),
                            ),
                            SizedBox(width: 6),
                            Text(
                              'LOCAL PARTICIPATION RADAR',
                              style: TextStyle(
                                color: AppColors.emerald,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 2),
                        Text(
                          currentHub?.name ?? 'Nearby Hubs',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.radar, color: AppColors.questBlue, size: 16),
                        SizedBox(width: 6),
                        Text(
                          radarState.nearbyMembers.isEmpty
                              ? '0 Active'
                              : '${radarState.nearbyMembers.length} Active',
                          style: TextStyle(
                            color: radarState.nearbyMembers.isEmpty
                                ? AppColors.textMuted
                                : AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Hub Selector Pills
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: 16),
                itemCount: radarState.hubs.length,
                separatorBuilder: (context, index) => SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final hub = radarState.hubs[index];
                  final isSelected = hub.id == radarState.selectedHubId;
                  return ChoiceChip(
                    label: Text('${hub.name} (${hub.distanceMiles} mi)'),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) {
                        HapticFeedback.selectionClick();
                        radarNotifier.selectHub(hub.id);
                        setState(() {
                          _selectedMember = null;
                          _selectedBeacon = null;
                        });
                      }
                    },
                    selectedColor: AppColors.questBlue.withValues(alpha: 0.25),
                    backgroundColor: AppColors.card,
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.questBlue
                          : AppColors.border,
                    ),
                    labelStyle: TextStyle(
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textMuted,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 12,
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: 12),

            // Main Radar Pulse Canvas & Interactive Overlay
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = min(
                    constraints.maxWidth - 32,
                    constraints.maxHeight - 20,
                  );

                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      // Animated Radar Screen
                      AnimatedBuilder(
                        animation: _sweepController,
                        builder: (context, child) {
                          return CustomPaint(
                            size: Size(size, size),
                            painter: _RadarSweepPainter(
                              sweepAngle: _sweepController.value * 2 * pi,
                            ),
                          );
                        },
                      ),

                      // User Center Point
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.questBlue,
                          border: Border.all(
                            color: AppColors.textPrimary,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.questBlue.withValues(alpha: 0.6),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Icon(
                          LucideIcons.user,
                          color: AppColors.textPrimary,
                          size: 16,
                        ),
                      ),

                      // Member Blips on Radar
                      ...radarState.nearbyMembers.map((member) {
                        final angle = member.angleRatio * 2 * pi;
                        final radius = (size / 2) * member.radiusRatio;
                        final x = (size / 2) + (radius * cos(angle)) - 18;
                        final y = (size / 2) + (radius * sin(angle)) - 18;
                        final isSelected = _selectedMember?.id == member.id;

                        return Positioned(
                          left: (constraints.maxWidth - size) / 2 + x,
                          top: (constraints.maxHeight - size) / 2 + y,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _selectedMember = isSelected ? null : member;
                              });
                            },
                            child: AnimatedContainer(
                              duration: Duration(milliseconds: 200),
                              width: isSelected ? 42 : 34,
                              height: isSelected ? 42 : 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.gold
                                      : AppColors.emerald,
                                  width: isSelected ? 2.5 : 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        (isSelected
                                                ? AppColors.gold
                                                : AppColors.emerald)
                                            .withValues(alpha: 0.5),
                                    blurRadius: 8,
                                  ),
                                ],
                                image: DecorationImage(
                                  image: AppAvatar.cachedImageProvider(member.avatar),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      // Active Beacon Pins on Radar
                      ...radarState.activeBeacons.map((beacon) {
                        final angle = beacon.angleRatio * 2 * pi;
                        final radius = (size / 2) * beacon.radiusRatio;
                        final x = (size / 2) + (radius * cos(angle)) - 20;
                        final y = (size / 2) + (radius * sin(angle)) - 20;
                        final isSelected = _selectedBeacon?.id == beacon.id;

                        return Positioned(
                          left: (constraints.maxWidth - size) / 2 + x,
                          top: (constraints.maxHeight - size) / 2 + y,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _selectedBeacon = isSelected ? null : beacon;
                                _selectedMember = null;
                              });
                            },
                            child: AnimatedBuilder(
                              animation: _sweepController,
                              builder: (context, child) {
                                final pulse = sin(
                                  (_sweepController.value * 2 * pi) +
                                      (beacon.angleRatio * 4),
                                ).abs();
                                return Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Radiating beacon pulse ring
                                    Container(
                                      width: 44 + (pulse * 14),
                                      height: 44 + (pulse * 14),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.coral.withValues(
                                            alpha: 0.8 - (pulse * 0.5),
                                          ),
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    // Core beacon marker
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      width: isSelected ? 42 : 36,
                                      height: isSelected ? 42 : 36,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            AppColors.coral,
                                            Color(0xFFFF8A00),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.gold
                                              : Colors.white,
                                          width: isSelected ? 2.5 : 2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.coral.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 10,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          LucideIcons.podcast,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        );
                      }),
                      if (radarState.nearbyMembers.isEmpty &&
                          radarState.activeBeacons.isEmpty)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 40),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.radar,
                                  size: 40,
                                  color: AppColors.textMuted.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No builders active on radar right now',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),

            // Bottom Selected Beacon Card, Member Card, or Check-In Action
            if (_selectedBeacon != null)
              RadarBeaconCard(
                beacon: _selectedBeacon!,
                currentUserId: ref.read(authProvider).user?.id ?? '',
                isMember:
                    ref.read(authProvider).accessLevel == AccessLevel.member,
                onClose: () {
                  HapticFeedback.lightImpact();
                  setState(() => _selectedBeacon = null);
                },
                onPromptSignIn: () => _promptSignIn('join meetups'),
                onJoin: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final success =
                      await radarNotifier.joinBeacon(_selectedBeacon!.id);
                  if (success && mounted) {
                    final currentUserId =
                        ref.read(authProvider).user?.id ?? '';
                    setState(() {
                      _selectedBeacon = _selectedBeacon?.copyWith(
                        attendeeIds: [
                          ..._selectedBeacon!.attendeeIds,
                          currentUserId,
                        ],
                      );
                    });
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('🎉 Joined Beacon! +25 XP awarded.'),
                        backgroundColor: AppColors.emerald,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
              )
            else if (_selectedMember != null)
              RadarMemberCard(
                member: _selectedMember!,
                onClose: () {
                  HapticFeedback.lightImpact();
                  setState(() => _selectedMember = null);
                },
              )
            else if (currentHub != null)
              RadarCheckInBar(
                hub: currentHub,
                isCheckedIn: isCheckedIn,
                onToggleCheckIn: () {
                  if (isCheckedIn) {
                    HapticFeedback.mediumImpact();
                    radarNotifier.checkInToHub(currentHub.id);
                  } else {
                    HapticFeedback.heavyImpact();
                    final didCheckIn =
                        radarNotifier.checkInToHub(currentHub.id);
                    if (didCheckIn) {
                      ref.read(userProvider.notifier).addXp(currentHub.xpBonus);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppColors.card,
                          content: Row(
                            children: [
                              const Icon(
                                LucideIcons.circleCheck,
                                color: AppColors.emerald,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Checked in at ${currentHub.name}! +${currentHub.xpBonus} XP gained.',
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.coral,
        foregroundColor: Colors.white,
        elevation: 6,
        icon: const Icon(LucideIcons.podcast, size: 20),
        label: const Text(
          'Drop Beacon',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.3),
        ),
        onPressed: () {
          HapticFeedback.mediumImpact();
          DropBeaconSheet.show(
            context: context,
            notifier: radarNotifier,
            currentHub: currentHub,
            isMember:
                ref.read(authProvider).accessLevel == AccessLevel.member,
            onPromptSignIn: () => _promptSignIn('drop beacons'),
          );
        },
      ),
    );
  }



  void _promptSignIn(String action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Member Access Required',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Please sign in with a full account to $action and earn participation XP.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.questBlue,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/login');
            },
            child: const Text('Sign In', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _RadarSweepPainter extends CustomPainter {
  final double sweepAngle;

  _RadarSweepPainter({required this.sweepAngle});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Background circle fill with subtle radial gradient
    final bgPaint = Paint()
      ..shader = RadialGradient(
        colors: [AppColors.card, AppColors.surface.withValues(alpha: 0.95)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    // Outer glow ring
    final outerRingPaint = Paint()
      ..color = AppColors.emerald.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius, outerRingPaint);

    // Concentric grid circles
    final gridPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawCircle(center, radius * 0.33, gridPaint);
    canvas.drawCircle(center, radius * 0.66, gridPaint);

    // Crosshairs
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      gridPaint,
    );

    // Sweep Gradient Cone
    final sweepRect = Rect.fromCircle(center: center, radius: radius);
    final sweepGradient = SweepGradient(
      startAngle: 0.0,
      endAngle: pi / 2,
      colors: [
        AppColors.emerald.withValues(alpha: 0.4),
        AppColors.emerald.withValues(alpha: 0.0),
      ],
      transform: GradientRotation(sweepAngle - (pi / 2)),
    );

    final sweepPaint = Paint()
      ..shader = sweepGradient.createShader(sweepRect)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, radius, sweepPaint);

    // Leading sweep beam line
    final beamEnd = Offset(
      center.dx + (radius * cos(sweepAngle)),
      center.dy + (radius * sin(sweepAngle)),
    );
    final beamPaint = Paint()
      ..color = AppColors.emerald
      ..strokeWidth = 2.0;
    canvas.drawLine(center, beamEnd, beamPaint);
  }

  @override
  bool shouldRepaint(covariant _RadarSweepPainter oldDelegate) {
    return oldDelegate.sweepAngle != sweepAngle;
  }
}
