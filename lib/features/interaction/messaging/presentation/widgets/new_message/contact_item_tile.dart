import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class ContactItemTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? avatarUrl;
  final Color avatarBgColor;
  final VoidCallback onTap;

  const ContactItemTile({
    super.key,
    required this.title,
    this.subtitle,
    this.avatarUrl,
    required this.avatarBgColor,
    required this.onTap,
  });

  factory ContactItemTile.forQuestUser({
    required BuildContext context,
    required Map<String, dynamic> user,
    required Color avatarBgColor,
  }) {
    final name = (user['name'] as String?)?.trim();
    final displayName = (name != null && name.isNotEmpty)
        ? name
        : ((user['username'] as String?) ?? 'Explorer');
    final username = user['username'] as String?;
    final avatarUrl = user['avatar_url'] as String?;
    final uid = user['id'] as String;

    final subtitle = (username != null && username.isNotEmpty)
        ? '@$username'
        : 'last seen recently';

    return ContactItemTile(
      title: displayName,
      subtitle: subtitle,
      avatarUrl: avatarUrl,
      avatarBgColor: avatarBgColor,
      onTap: () {
        HapticFeedback.lightImpact();
        final encodedName = Uri.encodeComponent(displayName);
        final encodedAvatar =
            avatarUrl != null ? Uri.encodeComponent(avatarUrl) : '';
        context.push('/connect/$uid?name=$encodedName&avatar=$encodedAvatar');
      },
    );
  }

  factory ContactItemTile.forDeviceContact({
    required BuildContext context,
    required dynamic contact,
    required Color avatarBgColor,
  }) {
    final displayName = contact.displayName ?? 'Contact';
    String phone = '';
    try {
      final phones = contact.phones;
      if (phones != null && phones.isNotEmpty) {
        phone = phones.first.number ?? '';
      }
    } catch (_) {}
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');

    return ContactItemTile(
      title: displayName,
      subtitle: phone.isNotEmpty ? phone : 'last seen recently',
      avatarUrl: null,
      avatarBgColor: avatarBgColor,
      onTap: () {
        HapticFeedback.lightImpact();
        if (cleanPhone.isNotEmpty) {
          final encodedName = Uri.encodeComponent(displayName);
          final encodedPhone = Uri.encodeComponent(cleanPhone);
          context.push('/connect/sms_$cleanPhone?name=$encodedName&phone=$encodedPhone');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Contact has no valid phone number')),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final initial = title.trim().isNotEmpty ? title.trim()[0].toUpperCase() : 'U';

    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        leading: CircleAvatar(
          radius: 22,
          backgroundColor: avatarBgColor,
          backgroundImage: (avatarUrl != null && avatarUrl!.isNotEmpty)
              ? NetworkImage(avatarUrl!)
              : null,
          child: (avatarUrl == null || avatarUrl!.isEmpty)
              ? Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                )
              : null,
        ),
        title: Text(
          title,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          subtitle ?? 'last seen recently',
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 13,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: onTap,
      ),
    );
  }
}
