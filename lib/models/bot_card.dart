// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/character_card.dart';

import 'card_mode.dart';

const botCardExtension = cardModeExtension;
const botPresentation = 'bot_prose';
const botInstructionsLimit = 2000;

Map<String, dynamic>? botOpeningMetadata(BotCardSnapshot? snapshot) =>
    snapshot == null ? null : {'presentation': botPresentation};

extension BotCardFields on CharacterCard {
  bool get isBotCard => cardMode == CardMode.bot;

  String get behaviorInstructions {
    if (!isBotCard) return '';
    final mode = rawExtensions![cardModeExtension] as Map;
    return mode[CardMode.bot.rulesKey] as String? ?? '';
  }

  void setBotCard(bool enabled, String guidance) {
    if (enabled || isBotCard) {
      setCardMode(enabled ? CardMode.bot : CardMode.character, guidance);
    }
  }
}

String limitBotInstructions(String instructions) =>
    String.fromCharCodes(instructions.trim().runes.take(botInstructionsLimit));

/// The Bot’s role and examples stay with a conversation when its
/// library card or group template is edited.
class BotCardSnapshot {
  final String scope;
  final String instructions;
  final String description;
  final String personality;
  final String examples;

  const BotCardSnapshot({
    required this.scope,
    required this.instructions,
    required this.description,
    required this.personality,
    required this.examples,
  });

  static BotCardSnapshot? fromCard(CharacterCard? card) =>
      card == null || !card.isBotCard
      ? null
      : BotCardSnapshot(
          scope: card.scenario,
          instructions: limitBotInstructions(card.behaviorInstructions),
          description: card.description,
          personality: card.personality,
          examples: card.mesExample,
        );

  static BotCardSnapshot? fromJson(Object? json) {
    if (json is! Map || json['version'] != 1) return null;
    String string(String key) => json[key] is String ? json[key] as String : '';
    return BotCardSnapshot(
      scope: string('scope'),
      instructions: limitBotInstructions(string('instructions')),
      description: string('description'),
      personality: string('personality'),
      examples: string('examples'),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'scope': scope,
    'instructions': instructions,
    'description': description,
    'personality': personality,
    'examples': examples,
  };

  String promptRole(String name) => [
    'Bot speaker: $name',
    if (description.trim().isNotEmpty) 'Role: ${description.trim()}',
    if (personality.trim().isNotEmpty) 'Personality: ${personality.trim()}',
    if (scope.trim().isNotEmpty) 'Scope: ${scope.trim()}',
    if (instructions.isNotEmpty) 'Behavior instructions: $instructions',
  ].join('\n');
}

Map<String, BotCardSnapshot> readGroupBots(Object? json) {
  if (json is! Map) return {};
  final result = <String, BotCardSnapshot>{};
  for (final entry in json.entries) {
    final snapshot = BotCardSnapshot.fromJson(entry.value);
    if (entry.key is String && snapshot != null) {
      result[entry.key as String] = snapshot;
    }
  }
  return result;
}
