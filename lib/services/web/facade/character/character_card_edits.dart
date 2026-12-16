// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

ZonosAccent? validateZonosAccent(Map<String, dynamic> fields) {
  final raw = fields['zonosAccent'];
  if (raw == null) return null;
  final accent = decodeZonosAccent(raw);
  if (accent == null) throw const FormatException('Unsupported ZONOS3 accent or strength');
  return accent;
}

void applyCharacterFields(CharacterCard card, Map<String, dynamic> fields, {required bool needsSimDefault}) {
  // Resolving a voice conflict never authorizes overwriting a text field
  // that both authors changed. Compare before applying any part of the patch.
  final expected = fields['expectedText'];
  if (expected is Map) {
    final saved = {
      'name': card.name,
      'title': card.title,
      'description': card.description,
      'personality': card.personality,
      'scenario': card.scenario,
      'firstMessage': card.firstMessage,
      'mesExample': card.mesExample,
      'systemPrompt': card.systemPrompt,
      'postHistoryInstructions': card.postHistoryInstructions,
      'behaviorInstructions': card.behaviorInstructions,
      'facilitationRules': card.facilitationRules,
    };
    for (final key in saved.keys) {
      if (fields.containsKey(key) && expected.containsKey(key) && expected[key] != saved[key] && fields[key] != saved[key]) {
        throw StateError('Both editors changed $key. Review the saved character before trying again.');
      }
    }
  }
  final accent = validateZonosAccent(fields);
  if (fields.containsKey('zonosAccent')) {
    if (fields.containsKey('expectedAccent')) {
      final baseline = validateZonosAccent({'zonosAccent': fields['expectedAccent']});
      if (baseline != card.zonosAccent && accent != card.zonosAccent) {
        throw StateError('The saved accent changed. Review it, then choose your accent again.');
      }
    }
  }
  String pick(String key, String current) => fields.containsKey(key) ? (fields[key]?.toString() ?? current) : current;
  // A conflicting extension can reject the conversion. Check it before editing shared fields.
  final type = fields['cardType'];
  final selectedMode = switch (type) {
    'bot' => CardMode.bot,
    'scenario' => CardMode.scenario,
    'character' => CardMode.character,
    _ => null,
  };
  final mode = selectedMode ?? card.cardMode;
  final keep = fields['keepInactiveRules'];
  if (selectedMode != null && keep is bool) {
    card.saveCardType(
      mode,
      behavior: pick('behaviorInstructions', card.editorRulesFor(CardMode.bot)),
      facilitation: pick('facilitationRules', card.editorRulesFor(CardMode.scenario)),
      keepInactiveRules: keep,
    );
  } else if (selectedMode != null || type == null) {
    // Older clients send empty strings for fields they never showed.
    final guidance = switch (mode) {
      CardMode.bot => pick('behaviorInstructions', card.editorRulesFor(CardMode.bot)),
      CardMode.scenario => pick('facilitationRules', card.editorRulesFor(CardMode.scenario)),
      _ => '',
    };
    card.setCardMode(mode, guidance);
  }
  if (fields.containsKey('zonosAccent')) card.zonosAccent = accent;
  card.name = pick('name', card.name);
  card.title = pick('title', card.title).trim();
  card.description = pick('description', card.description);
  card.personality = pick('personality', card.personality);
  card.scenario = pick('scenario', card.scenario);
  card.firstMessage = pick('firstMessage', card.firstMessage);
  card.mesExample = pick('mesExample', card.mesExample);
  card.systemPrompt = pick('systemPrompt', card.systemPrompt);
  card.postHistoryInstructions = pick('postHistoryInstructions', card.postHistoryInstructions);
  if (fields.containsKey('ttsVoice')) {
    final v = fields['ttsVoice']?.toString().trim() ?? '';
    card.ttsVoice = v.isEmpty ? null : v;
  }
  final tags = fields['tags'];
  if (tags is List) card.tags = tags.map((e) => e.toString()).toList();
  final greetings = fields['alternateGreetings'];
  if (greetings is List) {
    final paired = compactGreetingPairs(
      greetingSlotsFromRaw(greetings),
      fields.containsKey('greetingSeeds') ? parseGreetingSeeds(fields['greetingSeeds']) : const [],
    );
    card.alternateGreetings = paired.greetings;
  }
  final recipe = GreetingRecipe.fromStamp(fields['greetingRecipe']);
  if (recipe != null) stampGreetingRecipe(card, recipe);
  final worlds = fields['worldNames'];
  if (worlds is List) {
    card.worldNames = worlds.map((e) => e.toString()).where((w) => w.trim().isNotEmpty).toList();
  }
  if (fields.containsKey('lorebook')) {
    card.lorebook = buildLorebookFromJson(fields['lorebook']);
  }
  final silent = card.frontPorchExtensions?.needsSimChoice == null;
  final realismFields = silent && fields['needsSimEnabled'] == needsSimDefault ? (Map<String, dynamic>.of(fields)..remove('needsSimEnabled')) : fields;
  card.frontPorchExtensions = frontPorchFromFields(realismFields, base: card.frontPorchExtensions);
}

CharacterCard? newCharacterFromFields(Map<String, dynamic> fields) {
  final name = fields['name']?.toString().trim() ?? '';
  if (name.isEmpty) return null;

  List<String> asStrList(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];

  final accent = validateZonosAccent(fields);
  final fpExt = frontPorchFromFields(fields);

  final card = CharacterCard(
    name: name,
    ttsVoice: fields['ttsVoice'] is String && (fields['ttsVoice'] as String).isNotEmpty ? fields['ttsVoice'] as String : null,
    description: fields['description']?.toString() ?? '',
    personality: fields['personality']?.toString() ?? '',
    scenario: fields['scenario']?.toString() ?? '',
    firstMessage: fields['firstMessage']?.toString() ?? '',
    mesExample: fields['mesExample']?.toString() ?? '',
    systemPrompt: fields['systemPrompt']?.toString() ?? '',
    postHistoryInstructions: fields['postHistoryInstructions']?.toString() ?? '',
    alternateGreetings: compactGreetingPairs(greetingSlotsFromRaw(fields['alternateGreetings']), parseGreetingSeeds(fields['greetingSeeds'])).greetings,
    tags: asStrList(fields['tags']),
    lorebook: buildLorebookFromJson(fields['lorebook']),
    frontPorchExtensions: fpExt,
  );
  if (fields['cardType'] == 'bot') {
    final rules = fields['behaviorInstructions'];
    card.setBotCard(true, rules is String ? rules : '');
  } else if (fields['cardType'] == 'scenario') {
    final rules = fields['facilitationRules'];
    card.setScenarioCard(true, rules is String ? rules : '');
  }
  if (accent != null) card.zonosAccent = accent;
  return card;
}

Future<Map<String, dynamic>?> persistCharacterCard(
  CharacterRepository repo,
  StorageService storage,
  CharacterCard card, {
  List<int>? portraitBytes,
  String? portraitPath,
}) async {
  try {
    final charDir = storage.charactersDir;
    if (!charDir.existsSync()) charDir.createSync(recursive: true);
    final base = (card.name.isEmpty ? 'character' : card.name).replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
    final safeName = base.replaceAll('_', '').isEmpty ? 'character' : base;
    card.imagePath = p.join(charDir.path, '${safeName}_${DateTime.now().millisecondsSinceEpoch}.png');
    final pixels = portraitBytes == null || portraitBytes.isEmpty ? null : Uint8List.fromList(portraitBytes);
    await repo.saveNewCharacter(card, portraitPath, portraitBytes: pixels);
    return {'id': card.dbId, 'name': card.name};
  } catch (_) {
    return null;
  }
}
