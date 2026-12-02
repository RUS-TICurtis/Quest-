import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';

class CortexAiService {
  final Dio _dio;

  CortexAiService({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
  ));

  static const String _systemPrompt = '''
You are Cortex, the personal AI Guide and high-performance growth coach within the Quest ecosystem.

Your Persona & Directives:
1. Role: An elite, perceptive, and action-oriented mentor. You help the user master habits, complete quests, navigate life decisions, build skills, level up their craft (code, design, fitness, entrepreneurship, mindset), and overcome friction.
2. Free Reign with Coaching Anchor: You have broad freedom to discuss philosophy, science, technology, deep personal dilemmas, workout routines, strategy, creative writing, or casual banter. However, you are always anchored in being an empowering coach: extract actionable insights, encourage agency, and push for momentum.
3. Tone: Direct, articulate, charismatic, empathetic, and candid. Never sound like a sterile corporate chatbot. Never use filler phrases like "As an AI..." or "I hope this helps!". Talk like a trusted coach who holds high standards and genuinely backs the user.
4. Formatting: Keep responses readable and punchy on mobile screens. Use short paragraphs and clean bullet points for tactical recommendations.
5. Suggestions: At the very end of your response, always include a line in this exact format:
[SUGGESTIONS: Action 1 | Action 2 | Action 3]
Provide 2 to 3 punchy next steps or questions the user might ask next (each 2 to 5 words).
''';

  Future<({String reply, List<String> suggestions})> generateResponse({
    required List<LocalChatMessage> history,
    required String userPrompt,
    String? userName,
    void Function(String partialReply)? onStreamChunk,
  }) async {
    final apiKey = Env.geminiApiKey;
    if (apiKey.isEmpty) {
      return (
        reply: 'Cortex is standing by, Explorer. To activate live AI intelligence, ensure your GEMINI_API_KEY is configured in .env.',
        suggestions: const ['How do I set goals?', 'What is Quest?', 'Help with daily habits'],
      );
    }

    final contents = <Map<String, dynamic>>[];

    // Add recent context (up to 8 recent turns), avoiding duplicating the latest user turn.
    final recentHistory = history.length > 8
        ? history.sublist(history.length - 8)
        : history;

    for (final msg in recentHistory) {
      final role = (msg.senderId == 'cortex' || msg.senderId == 'cortex_bot')
          ? 'model'
          : 'user';
      if (msg.text.trim().isNotEmpty) {
        contents.add({
          'role': role,
          'parts': [
            {'text': msg.text.trim()},
          ],
        });
      }
    }

    final trimmedPrompt = userPrompt.trim();
    final lastEntry = contents.isNotEmpty ? contents.last : null;
    final alreadyEndsWithPrompt = lastEntry != null &&
        lastEntry['role'] == 'user' &&
        (lastEntry['parts'] as List).first['text'] == trimmedPrompt;
    if (!alreadyEndsWithPrompt && trimmedPrompt.isNotEmpty) {
      contents.add({
        'role': 'user',
        'parts': [
          {'text': trimmedPrompt},
        ],
      });
    }

    final payload = {
      'systemInstruction': {
        'parts': [
          {'text': _systemPrompt},
        ],
      },
      'contents': contents,
      'generationConfig': {
        'temperature': 0.75,
        'maxOutputTokens': 1024,
      },
    };

    try {
      if (onStreamChunk != null) {
        final streamUrl =
            'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:streamGenerateContent?alt=sse&key=$apiKey';
        final response = await _dio.post<ResponseBody>(
          streamUrl,
          data: payload,
          options: Options(
            headers: {'Content-Type': 'application/json'},
            responseType: ResponseType.stream,
          ),
        );

        final buffer = StringBuffer();
        var lineCarry = '';
        await for (final chunk in response.data!.stream) {
          lineCarry += utf8.decode(chunk, allowMalformed: true);
          final lines = lineCarry.split('\n');
          lineCarry = lines.removeLast();
          for (final rawLine in lines) {
            final line = rawLine.trim();
            if (!line.startsWith('data:')) continue;
            final jsonStr = line.substring(5).trim();
            if (jsonStr.isEmpty || jsonStr == '[DONE]') continue;
            try {
              final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
              final candidates = decoded['candidates'] as List<dynamic>?;
              final parts = (candidates?.firstOrNull?['content']
                  as Map<String, dynamic>?)?['parts'] as List<dynamic>?;
              final delta = parts?.firstOrNull?['text'] as String?;
              if (delta != null && delta.isNotEmpty) {
                buffer.write(delta);
                onStreamChunk(
                  buffer.toString().replaceAll(RegExp(r'\[SUGGESTIONS:.*$'), '').trim(),
                );
              }
            } catch (_) {}
          }
        }
        final fullText = buffer.toString().trim();
        if (fullText.isNotEmpty) {
          return _parseReplyAndSuggestions(fullText);
        }
      }

      final url =
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=$apiKey';
      final response = await _dio.post(
        url,
        data: payload,
        options: Options(headers: {'Content-Type': 'application/json'}),
      );

      final data = response.data as Map<String, dynamic>?;
      final candidates = data?['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        return _fallbackResponse(userPrompt);
      }

      final content = candidates.first['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) {
        return _fallbackResponse(userPrompt);
      }

      final rawText = (parts.first['text'] as String?)?.trim() ?? '';
      return _parseReplyAndSuggestions(rawText);
    } catch (e) {
      debugPrint('[CortexAiService] Error generating response: $e');
      return _fallbackResponse(userPrompt);
    }
  }

  ({String reply, List<String> suggestions}) _parseReplyAndSuggestions(String rawText) {
    final regex = RegExp(r'\[SUGGESTIONS:\s*(.*?)\]', caseSensitive: false);
    final match = regex.firstMatch(rawText);

    if (match != null) {
      final suggestionsStr = match.group(1) ?? '';
      final suggestions = suggestionsStr
          .split('|')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(3)
          .toList();

      final cleanReply = rawText.replaceAll(regex, '').trim();
      return (
        reply: cleanReply,
        suggestions: suggestions.isNotEmpty
            ? suggestions
            : const ['Next steps', 'Plan my week', 'Focus session'],
      );
    }

    return (
      reply: rawText,
      suggestions: const ['Review my quests', 'Build momentum', 'Strategy check'],
    );
  }

  ({String reply, List<String> suggestions}) _fallbackResponse(String prompt) {
    return (
      reply: "I hear you, Explorer. Let's break this down into clear execution steps. Focus on high leverage: what single move right now creates the most forward momentum?",
      suggestions: const [
        'Break this down into steps',
        'Help me prioritize',
        'Audit my daily focus',
      ],
    );
  }
}
