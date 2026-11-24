import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/features/society/communities/data/community_post.dart';

final communityPostsProvider = FutureProvider.autoDispose
    .family<List<CommunityPost>, String>((ref, communityId) async {
  try {
    final response = await Supabase.instance.client
        .from('community_posts')
        .select('id, community_id, author_id, content, media_urls, media_types, upvotes, comment_count, created_at, profiles(name, avatar_url)')
        .eq('community_id', communityId)
        .order('created_at', ascending: false)
        .limit(30);

    return (response as List<dynamic>).map((row) {
      final json = row as Map<String, dynamic>;
      final profile = json['profiles'] as Map<String, dynamic>?;
      final authorName = (profile?['name'] as String?)?.trim() ?? 'Explorer';
      final authorAvatar = profile?['avatar_url'] as String?;

      final rawMediaUrls = json['media_urls'];
      final List<String> mediaUrls = [];
      if (rawMediaUrls is List) {
        mediaUrls.addAll(rawMediaUrls.map((e) => e.toString()));
      }

      final rawMediaTypes = json['media_types'];
      final List<String> mediaTypes = [];
      if (rawMediaTypes is List) {
        mediaTypes.addAll(rawMediaTypes.map((e) => e.toString()));
      }

      return CommunityPost(
        id: json['id']?.toString() ?? '',
        communityId: json['community_id']?.toString() ?? communityId,
        authorId: json['author_id']?.toString() ?? '',
        authorName: authorName,
        authorAvatar: authorAvatar,
        content: json['content'] as String? ?? '',
        mediaUrls: mediaUrls,
        mediaTypes: mediaTypes,
        upvotes: (json['upvotes'] as num?)?.toInt() ?? 0,
        commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
        createdAt: json['created_at'] != null
            ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
            : DateTime.now(),
      );
    }).toList();
  } catch (_) {
    return const [];
  }
});
