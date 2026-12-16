// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'character_card.dart';

const cardModeExtension = 'front_porch_card_mode';

const _inactiveRules = 'front_porch_inactive_card_rules';

enum CardMode {
  character('Character'),
  scenario('Scenario', 'facilitation_rules'),
  bot('Bot', 'behavior_instructions'),
  unsupported('Unsupported card type');

  const CardMode(this.label, [this.rulesKey]);

  final String label;
  final String? rulesKey;
}

extension CharacterCardMode on CharacterCard {
  CardMode get cardMode {
    final extensions = rawExtensions;
    if (extensions?.containsKey(cardModeExtension) != true) {
      return CardMode.character;
    }
    final mode = extensions![cardModeExtension];
    if (mode is Map && mode['version'] == 1) {
      for (final type in [CardMode.scenario, CardMode.bot]) {
        final key = type.rulesKey!;
        if (mode['kind'] == type.name &&
            (!mode.containsKey(key) || mode[key] is String)) {
          return type;
        }
      }
    }
    return CardMode.unsupported;
  }

  String get cardTypeLabel => cardMode.name;
  bool get hasUnsupportedCardMode => cardMode == CardMode.unsupported;

  /// Only editors read inactive rules. Chat and previews read the active
  /// extension through behaviorInstructions and facilitationRules.
  String editorRulesFor(CardMode type) {
    if (hasUnsupportedCardMode || type.rulesKey == null) return '';
    final block =
        rawExtensions?[cardMode == type ? cardModeExtension : _inactiveRules];
    final rules = block is Map ? block[type.rulesKey] : null;
    return rules is String ? rules : '';
  }

  void saveCardType(
    CardMode type, {
    required String behavior,
    required String facilitation,
    required bool keepInactiveRules,
  }) {
    if (hasUnsupportedCardMode || type == CardMode.unsupported) return;
    setCardMode(type, type == CardMode.bot ? behavior : facilitation);
    final saved = <String, String>{
      if (keepInactiveRules &&
          type != CardMode.bot &&
          behavior.trim().isNotEmpty)
        CardMode.bot.rulesKey!: behavior.trim(),
      if (keepInactiveRules &&
          type != CardMode.scenario &&
          facilitation.trim().isNotEmpty)
        CardMode.scenario.rulesKey!: facilitation.trim(),
    };
    if (saved.isEmpty && rawExtensions?.containsKey(_inactiveRules) != true) {
      return;
    }
    final extensions = Map<String, dynamic>.of(rawExtensions ?? {});
    if (saved.isEmpty) {
      extensions.remove(_inactiveRules);
    } else {
      extensions[_inactiveRules] = saved;
    }
    rawExtensions = extensions;
  }

  void setCardMode(CardMode type, String rules) {
    final previousType = cardMode;
    if (previousType == CardMode.unsupported ||
        type == CardMode.unsupported ||
        (previousType == CardMode.character && type == CardMode.character)) {
      return;
    }
    final extensions = Map<String, dynamic>.of(rawExtensions ?? {});
    final key = type.rulesKey;
    if (key == null) {
      extensions.remove(cardModeExtension);
    } else {
      final previous = previousType == type
          ? Map<String, dynamic>.from(extensions[cardModeExtension] as Map)
          : <String, dynamic>{};
      final value = rules.trim();
      extensions[cardModeExtension] = {
        ...(previous..remove(key)),
        'version': 1,
        'kind': type.name,
        if (value.isNotEmpty) key: value,
      };
    }
    // Group row saves distinguish an empty map (clear) from null (omit).
    rawExtensions = extensions;
  }
}
