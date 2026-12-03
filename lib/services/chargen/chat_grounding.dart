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

library;

class EnhanceSelection {
  const EnhanceSelection({
    this.description = true,
    this.personality = true,
    this.exampleDialogue = true,
    this.scenario = false,
    this.greetings = false,
    this.lorebook = false,
    this.porchLife = false,
  });

  final bool description;
  final bool personality;
  final bool exampleDialogue;
  final bool scenario;
  final bool greetings;
  final bool lorebook;

  final bool porchLife;

  bool get needsEnrichment => description || personality || scenario;

  bool get anySelected => needsEnrichment || exampleDialogue || greetings || lorebook || porchLife;

  factory EnhanceSelection.fromJson(Map<String, dynamic> json) => EnhanceSelection(
    description: json['description'] as bool? ?? true,
    personality: json['personality'] as bool? ?? true,
    exampleDialogue: json['exampleDialogue'] as bool? ?? true,
    scenario: json['scenario'] as bool? ?? false,
    greetings: json['greetings'] as bool? ?? false,
    lorebook: json['lorebook'] as bool? ?? false,
    porchLife: json['porchLife'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'description': description,
    'personality': personality,
    'exampleDialogue': exampleDialogue,
    'scenario': scenario,
    'greetings': greetings,
    'lorebook': lorebook,
    'porchLife': porchLife,
  };
}

typedef ChatTurn = ({String speaker, String text});

String groundedConceptFor(String name, String concept, String grounding) {
  final g = grounding.trim();
  if (g.isEmpty) return concept;
  final lead = concept.trim().isEmpty ? '' : '${concept.trim()}\n\n';
  return '${lead}Build "$name" to match EXACTLY how they are portrayed in the '
      'roleplay excerpts below — their appearance, manner, role, speech, and '
      'relationships as actually shown. The excerpts also feature other '
      'characters (the narrator and the user); use ONLY the details that '
      'describe "$name" and ignore traits that clearly belong to someone '
      'else. Do not invent a conflicting identity.\n\n'
      'How "$name" has appeared in the scene so far:\n$g';
}

String buildChatExcerptBlock({
  required List<ChatTurn> turns,
  String recap = '',
  List<String> memoryCards = const [],
  required int maxChars,
}) {
  if (maxChars <= 0) return '';
  final sections = <String>[];
  var used = 0;

  final r = recap.trim();
  if (r.isNotEmpty) {
    final section = 'Where the story is:\n$r';
    if (used + section.length <= maxChars) {
      sections.add(section);
      used += section.length + 2;
    }
  }

  final cards = memoryCards.map((c) => c.trim()).where((c) => c.isNotEmpty);
  if (cards.isNotEmpty) {
    final section = 'Key memories:\n${cards.map((c) => '- $c').join('\n')}';
    if (used + section.length <= maxChars) {
      sections.add(section);
      used += section.length + 2;
    }
  }

  final kept = <String>[];
  for (final turn in turns.reversed) {
    final text = turn.text.trim();
    if (text.isEmpty) continue;
    final line = '${turn.speaker}: $text';
    if (used + line.length + 1 > maxChars) break;
    kept.add(line);
    used += line.length + 1;
  }
  if (kept.isNotEmpty) {
    sections.add(kept.reversed.join('\n'));
  }

  return sections.join('\n\n');
}

int enhanceGroundingCharBudget({required bool isLocalKobold, required int contextSize}) {
  final freeContextTokens = isLocalKobold ? contextSize - 3000 : 120000;
  final tokens = freeContextTokens.clamp(0, 3000);
  return tokens * 4;
}
