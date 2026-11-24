import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'leaderboard_provider.dart';

abstract class LeaderboardRepository {
  Future<List<LeaderboardEntry>> getMembers();
  Future<List<GuildRanking>> getGuilds();
}

class SupabaseLeaderboardRepository implements LeaderboardRepository {
  final SupabaseClient _supabase;

  SupabaseLeaderboardRepository(this._supabase);

  @override
  Future<List<LeaderboardEntry>> getMembers() async {
    final response = await _supabase
        .from('leaderboard')
        .select()
        .order('rank', ascending: true);

    return (response as List<dynamic>)
        .map((entry) => LeaderboardEntry.fromJson(entry))
        .toList();
  }

  @override
  Future<List<GuildRanking>> getGuilds() async {
    try {
      final response = await _supabase
          .from('communities')
          .select()
          .order('member_count', ascending: false)
          .limit(20);

      final list = response as List<dynamic>;
      if (list.isNotEmpty) {
        return list.asMap().entries.map((entry) {
          final index = entry.key;
          final json = entry.value as Map<String, dynamic>;
          final memberCount =
              (json['member_count'] ?? json['memberCount'] as num?)?.toInt() ?? 1;
          final weeklyXp =
              (json['weekly_xp'] as num?)?.toInt() ?? (memberCount * 125);
          return GuildRanking(
            rank: index + 1,
            id: json['id']?.toString() ?? 'guild_$index',
            name: json['name'] as String? ?? 'Guild',
            category: json['category'] as String? ?? 'General',
            membersCount: memberCount,
            weeklyXp: weeklyXp,
            bannerUrl: (json['banner_url'] ?? json['bannerUrl'] as String?) ??
                'https://images.unsplash.com/photo-1556761175-4b46a572b786?w=500',
          );
        }).toList();
      }
    } catch (_) {
      // Fallback if network is offline or table uninitialized
    }
    return [];
  }
}

final leaderboardRepositoryProvider = Provider<LeaderboardRepository>((ref) {
  return SupabaseLeaderboardRepository(Supabase.instance.client);
});
