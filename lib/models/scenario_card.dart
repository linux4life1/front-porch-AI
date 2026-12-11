// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/character_card.dart';

import 'card_mode.dart';

const scenarioCardExtension = cardModeExtension;
const scenarioPresentation = 'scenario_prose';
const scenarioRulesLimit = 2000;
const defaultScenarioFacilitationRules =
    'Narrate the setting and incidental characters. Leave the player’s '
    'actions and dialogue to them.';

Map<String, dynamic>? scenarioOpeningMetadata(ScenarioCardSnapshot? snapshot) =>
    snapshot == null ? null : {'presentation': scenarioPresentation};

extension ScenarioCardFields on CharacterCard {
  bool get isScenarioCard => cardMode == CardMode.scenario;

  String get facilitationRules {
    if (!isScenarioCard) return '';
    final mode = rawExtensions![cardModeExtension] as Map;
    return mode[CardMode.scenario.rulesKey] as String? ?? '';
  }

  void setScenarioCard(bool enabled, String guidance) {
    if (enabled || isScenarioCard) {
      setCardMode(enabled ? CardMode.scenario : CardMode.character, guidance);
    }
  }
}

String limitScenarioRules(String rules) =>
    String.fromCharCodes(rules.trim().runes.take(scenarioRulesLimit));

/// The facilitator's premise and examples stay with a conversation when its
/// library card or group template is edited.
class ScenarioCardSnapshot {
  final String setting;
  final String rules;
  final String description;
  final String personality;
  final String examples;

  const ScenarioCardSnapshot({
    required this.setting,
    required this.rules,
    required this.description,
    required this.personality,
    required this.examples,
  });

  static ScenarioCardSnapshot? fromCard(CharacterCard? card) =>
      card == null || !card.isScenarioCard
      ? null
      : ScenarioCardSnapshot(
          setting: card.scenario,
          rules: limitScenarioRules(card.facilitationRules),
          description: card.description,
          personality: card.personality,
          examples: card.mesExample,
        );

  static ScenarioCardSnapshot? fromJson(Object? json) {
    if (json is! Map || json['version'] != 1) return null;
    String string(String key) => json[key] is String ? json[key] as String : '';
    return ScenarioCardSnapshot(
      setting: string('setting'),
      rules: limitScenarioRules(string('rules')),
      description: string('description'),
      personality: string('personality'),
      examples: string('examples'),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'setting': setting,
    'rules': rules,
    'description': description,
    'personality': personality,
    'examples': examples,
  };

  String get guidance => [
    if (description.trim().isNotEmpty) description.trim(),
    if (personality.trim().isNotEmpty) personality.trim(),
    if (rules.isNotEmpty) 'Facilitation rules: $rules',
  ].join('\n');
}

Map<String, ScenarioCardSnapshot> readGroupScenarios(Object? json) {
  if (json is! Map) return {};
  final result = <String, ScenarioCardSnapshot>{};
  for (final entry in json.entries) {
    final snapshot = ScenarioCardSnapshot.fromJson(entry.value);
    if (entry.key is String && snapshot != null) {
      result[entry.key as String] = snapshot;
    }
  }
  return result;
}
