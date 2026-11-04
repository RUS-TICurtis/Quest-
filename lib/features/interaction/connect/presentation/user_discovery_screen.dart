import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/contacts/device_contacts_service.dart';
import 'package:quest/core/sms/presentation/sms_compose_sheet.dart';
import 'package:quest/core/sms/sms_service.dart';

class UserDiscoveryScreen extends ConsumerStatefulWidget {
  const UserDiscoveryScreen({super.key});

  @override
  ConsumerState<UserDiscoveryScreen> createState() =>
      _UserDiscoveryScreenState();
}

class _UserDiscoveryScreenState extends ConsumerState<UserDiscoveryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  List<Map<String, dynamic>> _networkUsers = [];
  bool _isLoadingNetwork = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadNetworkUsers();
    // Prompt for SMS and contacts permissions
    _requestAppPermissions();
  }

  Future<void> _requestAppPermissions() async {
    try {
      await SmsService().requestPermissions();
      await ref.read(deviceContactsServiceProvider).requestPermission();
    } catch (_) {}
  }

  Future<void> _loadNetworkUsers() async {
    setState(() => _isLoadingNetwork = true);
    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, full_name, username, avatar_url, bio')
          .order('full_name', ascending: true)
          .limit(100);

      if (mounted) {
        setState(() {
          _networkUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingNetwork = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingNetwork = false);
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: context.colors.background,
        elevation: 0,
        title: const Text(
          'New Message',
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: context.colors.questBlue,
          labelColor: Colors.white,
          unselectedLabelColor: context.colors.textMuted,
          tabs: const [
            Tab(text: 'Quest Users'),
            Tab(text: 'Phone Contacts & SMS'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: context.colors.card,
                borderRadius: BorderRadius.circular(20),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                cursorColor: context.colors.questBlue,
                onChanged: (val) {
                  setState(() => _searchQuery = val.trim());
                },
                decoration: InputDecoration(
                  hintText: 'Search by name, handle, or phone...',
                  hintStyle:
                      TextStyle(color: context.colors.textMuted, fontSize: 13),
                  prefixIcon: Icon(
                    Icons.search,
                    color: context.colors.textMuted,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildNetworkUsersTab(),
                _buildPhoneContactsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkUsersTab() {
    if (_isLoadingNetwork) {
      return const Center(child: CircularProgressIndicator());
    }

    final query = _searchQuery.toLowerCase();
    final filtered = _networkUsers.where((u) {
      if (query.isEmpty) return true;
      final name = (u['full_name'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      return name.contains(query) || username.contains(query);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty ? 'No users found' : 'No matching Quest users',
          style: TextStyle(color: context.colors.textMuted),
        ),
      );
    }

    return ListView.separated(
      itemCount: filtered.length,
      separatorBuilder: (_, _) =>
          Divider(color: context.colors.border, height: 1, indent: 70),
      itemBuilder: (context, index) {
        final user = filtered[index];
        final name = user['full_name'] as String? ?? 'Explorer';
        final username = user['username'] as String?;
        final avatarUrl = user['avatar_url'] as String?;

        return ListTile(
          leading: CircleAvatar(
            backgroundColor: context.colors.questBlue.withValues(alpha: 0.2),
            backgroundImage:
                avatarUrl != null ? NetworkImage(avatarUrl) : null,
            child: avatarUrl == null
                ? Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: TextStyle(color: context.colors.questBlue),
                  )
                : null,
          ),
          title: Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(
            username != null ? '@$username' : 'Member',
            style: TextStyle(color: context.colors.textMuted),
          ),
          trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white30),
          onTap: () {
            HapticFeedback.lightImpact();
            final uid = user['id'] as String;
            context.push('/connect/$uid');
          },
        );
      },
    );
  }

  Widget _buildPhoneContactsTab() {
    final contactsAsync = ref.watch(deviceContactsProvider);

    return contactsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.perm_contact_calendar, size: 48, color: Colors.white38),
            const SizedBox(height: 12),
            Text(
              'Permission required to read contacts',
              style: TextStyle(color: context.colors.textMuted),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => ref.refresh(deviceContactsProvider),
              child: const Text('Grant Access'),
            ),
          ],
        ),
      ),
      data: (contacts) {
        final query = _searchQuery.toLowerCase();
        final filtered = contacts.where((c) {
          final name = (c.displayName ?? '').toLowerCase();
          final hasPhone = c.phones.any((p) => p.number.contains(query));
          return query.isEmpty || name.contains(query) || hasPhone;
        }).toList();

        if (filtered.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.contacts_outlined, size: 48, color: Colors.white38),
                const SizedBox(height: 12),
                Text(
                  _searchQuery.isEmpty ? 'No contacts found' : 'No matching contacts',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('Direct SMS Compose'),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => const SmsComposeSheet(),
                    );
                  },
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          itemCount: filtered.length,
          separatorBuilder: (_, _) =>
              Divider(color: context.colors.border, height: 1, indent: 70),
          itemBuilder: (context, index) {
            final contact = filtered[index];
            final displayName = contact.displayName ?? 'Contact';
            final phone = contact.phones.isNotEmpty
                ? contact.phones.first.number
                : 'No phone number';

            return ListTile(
              leading: CircleAvatar(
                backgroundColor: context.colors.card,
                child: Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : '#',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(
                displayName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                phone,
                style: TextStyle(color: context.colors.textMuted),
              ),
              trailing: IconButton(
                icon: Icon(Icons.sms_outlined, color: context.colors.questBlue),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => SmsComposeSheet(
                      initialRecipient: phone.replaceAll(RegExp(r'[^\d+]'), ''),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}
