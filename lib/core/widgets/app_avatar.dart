import 'package:flutter/material.dart';

/// Reusable application-wide avatar component that guarantees an avatar image
/// or an elegant, styled first-name initial fallback.
class AppAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? name;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? fontSize;
  final bool isOnline;
  final bool showOnlineBadge;
  final VoidCallback? onTap;
  final Border? border;

  const AppAvatar({
    super.key,
    this.avatarUrl,
    this.name,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    this.fontSize,
    this.isOnline = false,
    this.showOnlineBadge = false,
    this.onTap,
    this.border,
  });

  /// Extracts the first character of the display name (uppercased).
  /// Falls back to 'U' (for User) if no valid name is available.
  static String getInitial(String? name) {
    if (name == null || name.trim().isEmpty) return 'U';
    final trimmed = name.trim();
    return trimmed.characters.first.toUpperCase();
  }

  /// Generates a consistent, aesthetically pleasant accent color for a user.
  static Color getAccentColor(String? name) {
    const palette = [
      Color(0xFF2563EB), // Quest Blue
      Color(0xFF7C3AED), // Violet
      Color(0xFF059669), // Emerald
      Color(0xFFD97706), // Amber
      Color(0xFFE11D48), // Rose
      Color(0xFF0891B2), // Cyan
      Color(0xFF4F46E5), // Indigo
      Color(0xFF0D9488), // Teal
      Color(0xFFDB2777), // Pink
    ];
    if (name == null || name.trim().isEmpty) return palette[0];
    final hash = name.trim().codeUnits.fold<int>(0, (prev, elem) => prev + elem);
    return palette[hash % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final initial = getInitial(name);
    final accentColor = getAccentColor(name);
    final bg = backgroundColor ?? accentColor.withValues(alpha: 0.2);
    final fg = foregroundColor ?? accentColor;
    final effectiveFontSize = fontSize ?? (radius * 0.85);

    final hasNetworkImage = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    Widget avatarWidget = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: border,
        image: hasNetworkImage
            ? DecorationImage(
                image: NetworkImage(avatarUrl!.trim()),
                fit: BoxFit.cover,
                onError: (_, _) {},
              )
            : null,
      ),
      alignment: Alignment.center,
      child: hasNetworkImage
          ? null
          : Text(
              initial,
              style: TextStyle(
                color: fg,
                fontSize: effectiveFontSize,
                fontWeight: FontWeight.bold,
                height: 1,
              ),
            ),
    );

    if (showOnlineBadge) {
      avatarWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          avatarWidget,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: (radius * 0.55).clamp(8.0, 14.0),
              height: (radius * 0.55).clamp(8.0, 14.0),
              decoration: BoxDecoration(
                color: isOnline ? const Color(0xFF10B981) : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: avatarWidget,
      );
    }

    return avatarWidget;
  }
}
