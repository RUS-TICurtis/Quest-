import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/contacts/device_contacts_service.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'widgets/new_message/new_message_search_bar.dart';
import 'widgets/new_message/new_message_actions_card.dart';
import 'widgets/new_message/message_yourself_card.dart';
import 'widgets/new_message/contact_item_tile.dart';
import 'widgets/new_message/add_contact_dialog.dart';

class NewMessageScreen extends ConsumerStatefulWidget {
  const NewMessageScreen({super.key});

  @override
  ConsumerState<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends ConsumerState<NewMessageScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoadingUsers = true;
  bool _sortAlphabetical = false;
  List<Map<String, dynamic>> _questUsers = [];

  static const List<Color> _avatarColors = [
    Color(0xFF2563EB), // Quest Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Gold
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFF06B6D4), // Cyan
    Color(0xFFEF4444), // Crimson
    Color(0xFFF97316), // Orange
  ];

  @override
  void initState() {
    super.initState();
    _loadQuestUsers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(deviceContactsProvider);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio, phone_number, created_at')
          .order('name', ascending: true)
          .limit(100);

      if (mounted) {
        setState(() {
          _questUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingUsers = false;
        });
      }
    } catch (e) {
      debugPrint('[NewMessageScreen] Error loading users: $e');
      if (mounted) {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

  Color _getAvatarColor(String seed) {
    if (seed.isEmpty) return _avatarColors.first;
    final index = seed.codeUnits.fold(0, (sum, c) => sum + c) % _avatarColors.length;
    return _avatarColors[index];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final contactsAsync = ref.watch(deviceContactsProvider);
    final userProfile = ref.watch(userProvider).value;
    final totalContacts = _questUsers.length + (contactsAsync.value?.length ?? 0);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New Message',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$totalContacts contacts',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              _sortAlphabetical ? Icons.sort_by_alpha_rounded : Icons.sort_rounded,
              color: colors.textPrimary,
            ),
            tooltip: _sortAlphabetical ? 'Sorted Alphabetically' : 'Sorted by Last Seen',
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _sortAlphabetical = !_sortAlphabetical);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: colors.questBlue,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        onPressed: () => AddContactDialog.show(context),
        child: const Icon(Icons.person_add_rounded, size: 24),
      ),
      body: CustomScrollView(
        slivers: [
          // 1. Search Bar (Telegram-style capsule)
          SliverToBoxAdapter(
            child: NewMessageSearchBar(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              onClear: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
            ),
          ),

          // 2. Action Inset Card & Personal Space
          if (_searchQuery.isEmpty) ...[
            SliverToBoxAdapter(
              child: NewMessageActionsCard(
                onAddContact: () => AddContactDialog.show(context),
              ),
            ),
            SliverToBoxAdapter(
              child: MessageYourselfCard(
                userName: userProfile?.name,
                avatarUrl: userProfile?.avatarUrl,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(
                  _sortAlphabetical
                      ? 'Sorted alphabetically'
                      : 'Sorted by last seen time',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],

          // 3. Contacts List
          _buildContactsList(contactsAsync),
        ],
      ),
    );
  }

  Widget _buildContactsList(AsyncValue<List<dynamic>> contactsAsync) {
    final colors = context.colors;
    final query = _searchQuery.toLowerCase();

    // Filter Quest Users
    final filteredUsers = _questUsers.where((u) {
      if (query.isEmpty) return true;
      final name = (u['name'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      final phone = (u['phone_number'] as String? ?? '').toLowerCase();
      return name.contains(query) || username.contains(query) || phone.contains(query);
    }).toList();

    // Filter Device Contacts safely without dynamic closure type mismatch
    final deviceContacts = contactsAsync.value ?? const [];
    final filteredContacts = <dynamic>[];
    for (final c in deviceContacts) {
      final name = (c.displayName as String? ?? '').toLowerCase();
      bool hasPhone = false;
      try {
        final phones = c.phones;
        if (phones != null) {
          for (final p in phones) {
            final numStr = (p.number as String? ?? '').toLowerCase();
            if (numStr.contains(query)) {
              hasPhone = true;
              break;
            }
          }
        }
      } catch (_) {}
      if (query.isEmpty || name.contains(query) || hasPhone) {
        filteredContacts.add(c);
      }
    }

    if (_sortAlphabetical) {
      filteredUsers.sort((a, b) {
        final aName = (a['name'] as String? ?? '').toLowerCase();
        final bName = (b['name'] as String? ?? '').toLowerCase();
        return aName.compareTo(bName);
      });
      filteredContacts.sort((a, b) {
        final aName = (a.displayName as String? ?? '').toLowerCase();
        final bName = (b.displayName as String? ?? '').toLowerCase();
        return aName.compareTo(bName);
      });
    }

    if (_isLoadingUsers && filteredUsers.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (filteredUsers.isEmpty && filteredContacts.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
          child: Center(
            child: Text(
              _searchQuery.isNotEmpty
                  ? 'No contacts match "$_searchQuery"'
                  : 'No contacts found',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted, fontSize: 14),
            ),
          ),
        ),
      );
    }

    final totalCount = filteredUsers.length + filteredContacts.length;

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index < filteredUsers.length) {
            final user = filteredUsers[index];
            final name = (user['name'] as String?)?.trim() ??
                (user['username'] as String?) ??
                'Explorer';
            return ContactItemTile.forQuestUser(
              context: context,
              user: user,
              avatarBgColor: _getAvatarColor(name),
            );
          } else {
            final contact = filteredContacts[index - filteredUsers.length];
            final displayName = contact.displayName ?? 'Contact';
            return ContactItemTile.forDeviceContact(
              context: context,
              contact: contact,
              avatarBgColor: _getAvatarColor(displayName),
            );
          }
        },
        childCount: totalCount,
      ),
    );
  }
}
