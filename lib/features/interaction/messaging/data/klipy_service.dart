import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:quest/core/env/env.dart';

class KlipyMediaItem {
  final String id;
  final String title;
  final String previewUrl;
  final String mediaUrl;

  const KlipyMediaItem({
    required this.id,
    required this.title,
    required this.previewUrl,
    required this.mediaUrl,
  });

  factory KlipyMediaItem.fromKlipy(Map<String, dynamic> json) {
    final formats = json['media_formats'] as Map<String, dynamic>? ?? {};
    final tinyGif = formats['tinygif'] as Map<String, dynamic>?;
    final gif = formats['gif'] as Map<String, dynamic>?;
    final webp = formats['webp'] as Map<String, dynamic>?;
    final preview = (tinyGif?['url'] ?? webp?['url'] ?? gif?['url'] ?? '').toString();
    final full = (gif?['url'] ?? webp?['url'] ?? tinyGif?['url'] ?? '').toString();

    return KlipyMediaItem(
      id: (json['id'] ?? '').toString(),
      title: (json['content_description'] ?? json['title'] ?? '').toString(),
      previewUrl: preview,
      mediaUrl: full,
    );
  }
}

class KlipyService {
  static const String _baseUrl = 'https://api.klipy.com/v2';

  String get _apiKey => Env.klipyApiKey;

  Future<List<KlipyMediaItem>> getTrending({
    bool stickers = false,
    int limit = 24,
  }) async {
    if (_apiKey.isEmpty) return const [];
    final endpoint = stickers ? 'featured' : 'featured';
    final uri = Uri.parse('$_baseUrl/$endpoint').replace(
      queryParameters: {
        'key': _apiKey,
        'limit': '$limit',
        if (stickers) 'searchfilter': 'sticker',
      },
    );
    return _fetch(uri);
  }

  Future<List<KlipyMediaItem>> search(
    String query, {
    bool stickers = false,
    int limit = 24,
  }) async {
    if (_apiKey.isEmpty || query.trim().isEmpty) {
      return getTrending(stickers: stickers, limit: limit);
    }
    final uri = Uri.parse('$_baseUrl/search').replace(
      queryParameters: {
        'key': _apiKey,
        'q': query.trim(),
        'limit': '$limit',
        if (stickers) 'searchfilter': 'sticker',
      },
    );
    return _fetch(uri);
  }

  Future<List<KlipyMediaItem>> _fetch(Uri uri) async {
    try {
      final client = HttpClient();
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        debugPrint('[KlipyService] HTTP ${res.statusCode}');
        client.close();
        return const [];
      }
      final raw = await res.transform(utf8.decoder).join();
      client.close();
      final body = jsonDecode(raw) as Map<String, dynamic>;
      final results = body['results'] as List<dynamic>? ?? const [];
      return results
          .whereType<Map<String, dynamic>>()
          .map(KlipyMediaItem.fromKlipy)
          .where((e) => e.mediaUrl.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('[KlipyService] Error: $e');
      return const [];
    }
  }
}
