import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_notification_banner.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class MainShell extends ConsumerWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  int _selectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/explore')) return 1;
    if (location.startsWith('/create')) return 2;
    if (location.startsWith('/connect')) return 3;
    if (location.startsWith('/profile')) return 4;
    return 0;
  }

  void _onTap(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/home');
        break;
      case 1:
        context.go('/explore');
        break;
      case 2:
        context.go('/create');
        break;
      case 3:
        context.go('/connect');
        break;
      case 4:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = _selectedIndex(context);
    final isWide = MediaQuery.of(context).size.width >= 768;

    final isOnlineAsync = ref.watch(isOnlineProvider);
    final isOnline = isOnlineAsync.value ?? true;

    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;
    final unreadCount =
        chatState?.threads.fold<int>(0, (sum, t) => sum + t.unreadCount) ?? 0;

    Widget bodyWithOfflineBanner(Widget content) {
      return Column(
        children: [
          const IncomingCallOverlay(),
          const ChatNotificationBanner(),
          if (!isOnline)
            Container(
              width: double.infinity,
              color: context.colors.amber.withValues(alpha: 0.9),
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: SafeArea(
                bottom: false,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(LucideIcons.wifiOff, size: 14, color: Colors.black87),
                    SizedBox(width: 6),
                    Text(
                      'Offline Mode — actions will sync when reconnected',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: content),
        ],
      );
    }

    if (isWide) {
      // Desktop/tablet: side navigation rail
      return Scaffold(
        backgroundColor: context.colors.background,
        body: bodyWithOfflineBanner(
          Row(
            children: [
              NavigationRail(
                backgroundColor: context.colors.surface,
                selectedIndex: idx,
                onDestinationSelected: (i) => _onTap(context, i),
                labelType: NavigationRailLabelType.all,
                selectedIconTheme:
                    IconThemeData(color: context.colors.questBlue),
                selectedLabelTextStyle: TextStyle(
                  color: context.colors.questBlue,
                  fontWeight: FontWeight.w600,
                ),
                unselectedIconTheme: IconThemeData(
                  color: context.colors.textMuted,
                ),
                unselectedLabelTextStyle: TextStyle(
                  color: context.colors.textMuted,
                ),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: context.colors.questBlue,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: context.colors.questBlue.withValues(
                                alpha: 0.4,
                              ),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(LucideIcons.zap, color: Colors.white, size: 22),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Quest',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.house),
                    selectedIcon: Icon(LucideIcons.house),
                    label: Text('Home'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.compass),
                    selectedIcon: Icon(LucideIcons.compass),
                    label: Text('Explore'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.camera, size: 24),
                    selectedIcon: Icon(LucideIcons.camera, size: 24),
                    label: Text('Create'),
                  ),
                  NavigationRailDestination(
                    icon: _buildConnectIcon(context, unreadCount, false),
                    selectedIcon: _buildConnectIcon(context, unreadCount, true),
                    label: const Text('Connect'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.user),
                    selectedIcon: Icon(LucideIcons.user),
                    label: Text('You'),
                  ),
                ],
              ),
              Expanded(child: child),
            ],
          ),
        ),
      );
    }

    // Mobile: bottom navigation bar (hidden on Create screen for immersive camera)
    return Scaffold(
      backgroundColor: context.colors.background,
      body: bodyWithOfflineBanner(child),
      bottomNavigationBar: idx == 2
          ? null
          : Container(
              color: context.colors.background,
              child: SafeArea(
                top: false,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: context.colors.border, width: 1),
                    ),
                  ),
                  child: BottomNavigationBar(
                currentIndex: idx,
                onTap: (i) => _onTap(context, i),
                backgroundColor: context.colors.background,
                elevation: 0,
                type: BottomNavigationBarType.fixed,
                selectedItemColor: context.colors.questBlue,
                unselectedItemColor: context.colors.textMuted,
                showSelectedLabels: true,
                showUnselectedLabels: true,
                selectedLabelStyle:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                unselectedLabelStyle:
                    const TextStyle(fontWeight: FontWeight.normal, fontSize: 11),
                items: [
                  const BottomNavigationBarItem(
                    icon: Icon(LucideIcons.house),
                    activeIcon: Icon(LucideIcons.house),
                    label: 'Home',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(LucideIcons.compass),
                    activeIcon: Icon(LucideIcons.compass),
                    label: 'Explore',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(LucideIcons.camera, size: 24),
                    activeIcon: Icon(LucideIcons.camera, size: 24),
                    label: 'Create',
                  ),
                  BottomNavigationBarItem(
                    icon: _buildConnectIcon(context, unreadCount, false),
                    activeIcon: _buildConnectIcon(context, unreadCount, true),
                    label: 'Connect',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(LucideIcons.user),
                    activeIcon: Icon(LucideIcons.user),
                    label: 'You',
                  ),
                ],
              ),
            ),
          ),
        ),
    );
  }

  Widget _buildConnectIcon(
      BuildContext context, int unreadCount, bool isActive) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(isActive ? LucideIcons.users : LucideIcons.users),
        if (unreadCount > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: Text(
                unreadCount > 9 ? '9+' : unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
