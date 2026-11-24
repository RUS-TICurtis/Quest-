import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/contacts/device_contacts_service.dart';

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
    _tabController.addListener(_onTabChanged);
    _loadNetworkUsers();
  }

  void _onTabChanged() {
    if (_tabController.index == 1 && mounted) {
      _requestContactsPermission();
    }
  }

  Future<void> _requestContactsPermission() async {
    try {
      await ref.read(deviceContactsServiceProvider).requestPermission();
      if (mounted) {
        ref.invalidate(deviceContactsProvider);
      }
    } catch (_) {}
  }

  Future<void> _loadNetworkUsers() async {
    setState(() => _isLoadingNetwork = true);
    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio')
          .order('created_at', ascending: false)
          .limit(100);

      if (mounted) {
        setState(() {
          _networkUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingNetwork = false;
        });
      }
    } catch (e) {
      debugPrint('[UserDiscovery] Error loading profiles: $e');
      if (mounted) {
        setState(() => _isLoadingNetwork = false);
      }
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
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
      final name = (u['name'] as String? ?? u['full_name'] as String? ?? '').toLowerCase();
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
        final name = (user['name'] as String?) ?? (user['full_name'] as String?) ?? 'Explorer';
        final username = user['username'] as String?;
        final avatarUrl = user['avatar_url'] as String?;

        return Material(
          color: Colors.transparent,
          child: ListTile(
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
              final encodedName = Uri.encodeComponent(name);
              final encodedAvatar = avatarUrl != null ? Uri.encodeComponent(avatarUrl) : '';
              context.push('/connect/$uid?name=$encodedName&avatar=$encodedAvatar');
            },
          ),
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
        final filtered = <dynamic>[];
        for (final c in contacts) {
          final name = (c.displayName ?? '').toLowerCase();
          bool hasPhone = false;
          try {
            for (final p in c.phones) {
              final numStr = p.number.toLowerCase();
              if (numStr.contains(query)) {
                hasPhone = true;
                break;
              }
            }
          } catch (_) {}
          if (query.isEmpty || name.contains(query) || hasPhone) {
            filtered.add(c);
          }
        }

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
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Direct SMS Conversation'),
                  onPressed: _showDirectSmsDialog,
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
            String phone = 'No phone number';
            try {
              final phones = contact.phones;
              if (phones != null && phones.isNotEmpty) {
                phone = phones.first.number ?? 'No phone number';
              }
            } catch (_) {}
            final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');

            void openContactChat() {
              if (cleanPhone.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Contact has no valid phone number')),
                );
                return;
              }
              HapticFeedback.lightImpact();
              final encodedName = Uri.encodeComponent(displayName);
              final encodedPhone = Uri.encodeComponent(cleanPhone);
              context.push(
                '/connect/sms_$cleanPhone?phone=$encodedPhone&name=$encodedName',
              );
            }

            return Material(
              color: Colors.transparent,
              child: ListTile(
                onTap: openContactChat,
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
                  icon: Icon(Icons.chat_bubble_outline_rounded, color: context.colors.questBlue),
                  tooltip: 'Open SMS Chat',
                  onPressed: openContactChat,
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showDirectSmsDialog() {
    final phoneController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: context.colors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'New SMS Conversation',
            style: TextStyle(color: context.colors.textPrimary, fontWeight: FontWeight.bold),
          ),
          content: TextField(
            controller: phoneController,
            autofocus: true,
            keyboardType: TextInputType.phone,
            style: TextStyle(color: context.colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Enter phone number (+1...)',
              hintStyle: TextStyle(color: context.colors.textMuted),
              prefixIcon: Icon(Icons.phone_outlined, color: context.colors.questBlue),
              filled: true,
              fillColor: context.colors.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: TextStyle(color: context.colors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.questBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                final raw = phoneController.text.trim();
                final clean = raw.replaceAll(RegExp(r'[^\d+]'), '');
                if (clean.isNotEmpty) {
                  Navigator.pop(ctx);
                  final encPhone = Uri.encodeComponent(clean);
                  context.push('/connect/sms_$clean?phone=$encPhone&name=$encPhone');
                }
              },
              child: const Text('Open Chat'),
            ),
          ],
        );
      },
    );
  }
}
