import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';

/// Semantic Quest iconography mapping for archetypes, ranks, quests, and events.
class QuestIcons {
  QuestIcons._();

  // Archetype Glyphs
  static const IconData builder = LucideIcons.wrench;
  static const IconData explorer = LucideIcons.compass;
  static const IconData connector = LucideIcons.users;
  static const IconData strategist = LucideIcons.trendingUp;
  static const IconData scholar = LucideIcons.bookOpen;
  static const IconData pioneer = LucideIcons.flag;

  // Gamification & Progression Glyphs
  static const IconData streak = LucideIcons.flame;
  static const IconData xpBadge = LucideIcons.award;
  static const IconData levelUp = LucideIcons.arrowUpCircle;
  static const IconData dailyQuest = LucideIcons.circleCheck;
  static const IconData legendaryQuest = LucideIcons.award;
  static const IconData guild = LucideIcons.shield;

  // Interaction & Multimedia Glyphs
  static const IconData voiceNote = LucideIcons.mic;
  static const IconData waveform = LucideIcons.audioLines;
  static const IconData aiGuide = LucideIcons.sparkles;
  static const IconData rsvp = LucideIcons.userCheck;
  static const IconData storyRing = LucideIcons.circleDot;

  // Archetype icon resolver
  static IconData forArchetype(String archetypeName) {
    switch (archetypeName.toLowerCase()) {
      case 'builder':
      case 'developer':
      case 'engineer':
        return builder;
      case 'explorer':
      case 'adventurer':
        return explorer;
      case 'connector':
      case 'community':
      case 'networker':
        return connector;
      case 'strategist':
      case 'founder':
      case 'leader':
        return strategist;
      case 'scholar':
      case 'researcher':
        return scholar;
      case 'pioneer':
      case 'creator':
        return pioneer;
      default:
        return LucideIcons.user;
    }
  }
}
