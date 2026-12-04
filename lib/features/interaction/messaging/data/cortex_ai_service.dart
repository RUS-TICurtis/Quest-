import 'package:flutter/foundation.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CortexAiService {
  final SupabaseClient? _supabase;

  CortexAiService([this._supabase]);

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
    final contents = <Map<String, dynamic>>[];

    // Add recent context (up to 8 recent turns), skipping synthetic welcome
    // messages and ensuring Gemini's strict user -> model alternation rule.
    final recentHistory = history.length > 10
        ? history.sublist(history.length - 10)
        : history;

    for (final msg in recentHistory) {
      if (msg.messageId == 'cortex_welcome') continue;
      final text = msg.text.trim();
      if (text.isEmpty) continue;
      final role = (msg.senderId == 'cortex' || msg.senderId == 'cortex_bot')
          ? 'model'
          : 'user';
      // Gemini requires the conversation to begin with a 'user' turn.
      if (contents.isEmpty && role == 'model') continue;

      if (contents.isNotEmpty && contents.last['role'] == role) {
        final parts = contents.last['parts'] as List<dynamic>;
        final prevText = (parts.first as Map<String, dynamic>)['text'] as String;
        (parts.first as Map<String, dynamic>)['text'] = '$prevText\n$text';
      } else {
        contents.add({
          'role': role,
          'parts': [
            {'text': text},
          ],
        });
      }
    }

    final trimmedPrompt = userPrompt.trim();
    if (trimmedPrompt.isNotEmpty) {
      if (contents.isNotEmpty && contents.last['role'] == 'user') {
        final parts = contents.last['parts'] as List<dynamic>;
        final prevText = (parts.first as Map<String, dynamic>)['text'] as String;
        if (prevText != trimmedPrompt && !prevText.endsWith(trimmedPrompt)) {
          (parts.first as Map<String, dynamic>)['text'] = '$prevText\n$trimmedPrompt';
        }
      } else {
        contents.add({
          'role': 'user',
          'parts': [
            {'text': trimmedPrompt},
          ],
        });
      }
    }

    if (contents.isEmpty) {
      return _fallbackResponse(userPrompt);
    }

    try {
      final client = _supabase ?? Supabase.instance.client;
      final res = await client.functions.invoke(
        'cortex-ai',
        body: {
          'systemPrompt': _systemPrompt,
          'contents': contents,
        },
      );

      final data = res.data;
      if (data is Map && data['text'] is String) {
        final rawText = (data['text'] as String).trim();
        if (rawText.isNotEmpty) {
          final parsed = _parseReplyAndSuggestions(rawText);
          onStreamChunk?.call(parsed.reply);
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[CortexAiService] cortex-ai Edge Function error: $e');
    }

    return _fallbackResponse(userPrompt);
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
