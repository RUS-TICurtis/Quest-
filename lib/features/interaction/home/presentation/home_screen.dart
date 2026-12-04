import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/society/events/data/events_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'widgets/level_up_dialog.dart';
import 'widgets/home_feed_preview_strip.dart';
import 'widgets/home_ai_coach_card.dart';

import 'package:quest/core/theme/app_colors_extension.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final userState = (ref.watch(userProvider).value ?? UserState.initial());
    final eventsState =
        (ref.watch(eventsProvider).value ?? EventsState.initial());

    // Trigger level up modal if user recently leveled up
    ref.listen<AsyncValue<UserState>>(userProvider, (previousAsync, nextAsync) {
      final next = nextAsync.value;
      if (next == null) return;
      if (next.recentlyLeveledUp) {
        LevelUpDialog.show(
          context,
          newLevel: next.level,
          onDismiss: () {
            ref.read(userProvider.notifier).dismissLevelUp();
          },
        );
      }
    });

    final progress = (userState.currentXp / userState.xpToNextLevel).clamp(
      0.0,
      1.0,
    );
    final upcomingEvents = eventsState.events.take(3).toList();

    return Scaffold(
      backgroundColor: context.colors.background,
      floatingActionButton: FloatingActionButton(
        backgroundColor: context.colors.questBlue,
        onPressed: () {
          HapticFeedback.lightImpact();
          _showQuickActionSheet(context);
        },
        child: Icon(LucideIcons.plus, color: context.colors.textPrimary),
      ),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            backgroundColor: context.colors.background,
            floating: true,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(LucideIcons.bell, color: Colors.white),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/notifications');
                },
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [


                  // XP Bar card
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: context.colors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Lvl ${userState.level} ${userState.archetypes.join(" & ")}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.colors.gold,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8),
                              Text(
                                '${userState.currentXp} / ${userState.xpToNextLevel} XP',
                                style: TextStyle(
                                  color: context.colors.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              backgroundColor: context.colors.surface,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                context.colors.gold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Instagram-style Experience Video Feed Strip
                  const HomeFeedPreviewStrip(),
                  const SizedBox(height: 20),

                  // Dynamic AI Coach Card
                  HomeAiCoachCard(userState: userState),
                  const SizedBox(height: 32),

                  // Daily Quests (Horizontal Carousel)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Daily Quests',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        Text(
                          _resetsInLabel(),
                          style: TextStyle(
                            color: context.colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 12),
                  SizedBox(
                    height: 90,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      itemCount: userState.dailyQuests.length,
                      itemBuilder: (context, index) {
                        return _questTile(
                          context,
                          userState.dailyQuests[index],
                        );
                      },
                    ),
                  ),
                  SizedBox(height: 32),

                  // Upcoming Events (Horizontal Carousel)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Upcoming Events',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            context.go('/events');
                          },
                          child: Text(
                            'See all',
                            style: TextStyle(
                              color: context.colors.questBlue,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 12),
                  if (upcomingEvents.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: context.colors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: context.colors.border),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              LucideIcons.calendarX,
                              color: context.colors.textMuted,
                              size: 40,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'No upcoming events',
                              style: TextStyle(
                                color: context.colors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Join more communities to see what\'s happening.',
                              style: TextStyle(
                                color: context.colors.textMuted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 120,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        itemCount: upcomingEvents.length,
                        itemBuilder: (context, index) {
                          return _eventTile(context, upcomingEvents[index]);
                        },
                      ),
                    ),
                  SizedBox(height: 48),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Time until local midnight (daily quest rollover is a backend concern;
  /// this only labels the calendar day boundary honestly).
  String _resetsInLabel() {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final left = midnight.difference(now);
    final h = left.inHours;
    final m = left.inMinutes % 60;
    return h > 0 ? 'Resets in ${h}h' : 'Resets in ${m}m';
  }

  Widget _questTile(BuildContext context, QuestItem quest) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        ref.read(userProvider.notifier).toggleQuest(quest.id);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: context.colors.surface,
            duration: Duration(seconds: 2),
            content: Row(
              children: [
                Icon(
                  quest.isDone ? LucideIcons.undo2 : LucideIcons.partyPopper,
                  color: quest.isDone
                      ? context.colors.textMuted
                      : context.colors.gold,
                  size: 20,
                ),
                SizedBox(width: 10),
                Text(
                  quest.isDone
                      ? 'Quest reset'
                      : '+${quest.xp} XP Earned! Great job!',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: Container(
        width: 200,
        margin: EdgeInsets.symmetric(horizontal: 4),
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: quest.isDone
                ? context.colors.emerald.withValues(alpha: 0.3)
                : context.colors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  quest.isDone
                      ? LucideIcons.circleCheck
                      : LucideIcons.circle,
                  color: quest.isDone
                      ? context.colors.emerald
                      : context.colors.border,
                  size: 20,
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.colors.gold.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '+${quest.xp} XP',
                    style: TextStyle(
                      color: context.colors.gold,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              quest.title,
              style: TextStyle(
                color: quest.isDone
                    ? context.colors.textMuted
                    : context.colors.textPrimary,
                decoration: quest.isDone ? TextDecoration.lineThrough : null,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _eventTile(BuildContext context, Event event) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/events/${event.id}');
      },
      child: Container(
        width: 220,
        margin: EdgeInsets.symmetric(horizontal: 4),
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    event.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                SizedBox(width: 8),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: context.colors.border),
                  ),
                  child: Text(
                    '${event.attendeesCount} going',
                    style: TextStyle(
                      color: context.colors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            Spacer(),
            Text(
              '${event.date}, ${event.time}',
              style: TextStyle(
                color: context.colors.questBlue,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 2),
            Text(
              event.location,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.colors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickActionSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Actions',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: context.colors.textPrimary,
                ),
              ),
              SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.questBlue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.circlePlay, color: context.colors.questBlue),
                ),
                title: Text(
                  'Watch Video Feed',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Explore vertical video clips and creator updates',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/feed');
                },
              ),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.emerald.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.radar, color: context.colors.emerald),
                ),
                title: Text(
                  'Participation Radar & Check-In',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Scan nearby hubs and claim check-in XP',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/radar');
                },
              ),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.crimson.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.mic, color: context.colors.crimson),
                ),
                title: Text(
                  'Join Live Stage Room',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Founder fireside & live audio discussion',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/stage/stage_1');
                },
              ),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.gold.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.barChart3, color: context.colors.gold),
                ),
                title: Text(
                  'Guild & Archetype Leaderboards',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Season 3 rankings & XP standings',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/leaderboard');
                },
              ),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.questBlue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.calendar, color: context.colors.questBlue),
                ),
                title: Text(
                  'Host an Event',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Publish a new workshop or meetup',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/organization');
                },
              ),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.colors.skyBlue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.lightbulb,
                    color: context.colors.skyBlue,
                  ),
                ),
                title: Text(
                  'Talk to Quest Guide',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Ask for personalized recommendations',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  context.push('/connect/ai_coach');
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
