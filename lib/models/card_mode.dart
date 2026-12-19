// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'character_card.dart';

const cardModeExtension = 'front_porch_card_mode';

const _inactiveRules = 'front_porch_inactive_card_rules';

/// The only extension entries owned by a type change.
const cardTypeExtensionKeys = [cardModeExtension, _inactiveRules];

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
    setCardMode(
      type,
      type == CardMode.bot ? behavior : facilitation,
      inactiveRules: {
        CardMode.bot: keepInactiveRules ? behavior : '',
        CardMode.scenario: keepInactiveRules ? facilitation : '',
      },
    );
  }

  void setCardMode(
    CardMode type,
    String rules, {
    Map<CardMode, String>? inactiveRules,
  }) {
    final previousType = cardMode;
    if (previousType == CardMode.unsupported ||
        type == CardMode.unsupported ||
        (previousType == CardMode.character &&
            type == CardMode.character &&
            inactiveRules == null)) {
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
    // A legacy editor only supplies the active type. Retire its old copy
    // even on a clear, leaving all other inactive fields alone.
    final original = extensions[_inactiveRules];
    final saved = original is Map
        ? Map<String, dynamic>.from(original)
        : <String, dynamic>{};
    for (final mode in [CardMode.bot, CardMode.scenario]) {
      final field = mode.rulesKey!;
      final value = mode == type ? '' : inactiveRules?[mode]?.trim();
      if (value == null) continue;
      if (value.isEmpty) {
        if (saved[field] is String) saved.remove(field);
      } else {
        if ((original != null && original is! Map) ||
            (saved.containsKey(field) && saved[field] is! String)) {
          throw const FormatException(
            'This card has an unsupported instruction format. Uncheck Keep to leave that data unchanged.',
          );
        }
        saved[field] = value;
      }
    }
    if (saved.isNotEmpty) {
      extensions[_inactiveRules] = saved;
    } else if (original is Map && original.isNotEmpty) {
      extensions.remove(_inactiveRules);
    }
    // Group row saves distinguish an empty map (clear) from null (omit).
    rawExtensions = extensions;
  }
}
