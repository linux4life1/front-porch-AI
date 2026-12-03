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

import 'package:front_porch_ai/models/greeting_realism_seed.dart';

enum TurnOrder { roundRobin, random }

extension TurnOrderLabel on TurnOrder {
  String get label => switch (this) {
    TurnOrder.roundRobin => 'Round Robin',
    TurnOrder.random => 'Random',
  };
}

class MemberAuthorNote {
  const MemberAuthorNote(this.note, this.strength, {this.enabled = true});
  final String note;
  final int strength;
  final bool enabled;

  Map<String, dynamic> toJson() => {'note': note, 'strength': strength, if (!enabled) 'enabled': false};

  @override
  bool operator ==(Object other) =>
      other is MemberAuthorNote && other.note == note && other.strength == strength && other.enabled == enabled;

  @override
  int get hashCode => Object.hash(note, strength, enabled);

  static Map<String, MemberAuthorNote> parseAll(Object? raw) {
    if (raw is! Map) return {};
    final out = <String, MemberAuthorNote>{};
    raw.forEach((k, v) {
      if (v is! Map) return;
      final note = (v['note'] ?? '').toString();
      if (note.trim().isEmpty) return;
      out['$k'] = MemberAuthorNote(
        note,
        ((v['strength'] as num?)?.toInt() ?? 4).clamp(1, 10),
        enabled: v['enabled'] != false,
      );
    });
    return out;
  }
}

class GroupChat {
  final String id;

  String? stableId;

  String name;
  TurnOrder turnOrder;
  bool autoAdvance; // auto-trigger next character after one responds
  bool directorMode; // start in director mode when entering this group
  String firstMessage; // custom group greeting (empty = use first character's)
  List<String> alternateGreetings;
  List<GreetingRealismSeed?> greetingSeeds;
  String scenario; // group-level scenario override (empty = use first character's)
  String systemPrompt; // group-level system prompt override (empty = use global)

  String defaultMemberRealismState;

  String baselineRealismState;

  Map<String, String> characterSystemPrompts;

  List<String> worldIds;

  List<String>? loreWorldIds;

  String groupLorebook;

  bool inheritCharacterLorebooks;

  bool chaosModeEnabled;

  bool chaosNsfwEnabled;

  String personality;
  String postHistoryInstructions;
  String mesExample;
  List<String> tags;

  String? storyStartDate;
  String? storyStartTime;

  bool realismVerificationEnabled;
  int realismVerificationStrictness;
  int realismVerificationMaxReprocesses;
  bool needsDirectorAuthority;

  Map<String, MemberAuthorNote> characterAuthorNotes;

  GroupChat({
    required this.id,
    required this.name,
    this.stableId,
    this.turnOrder = TurnOrder.roundRobin,
    this.autoAdvance = false,
    this.directorMode = false,
    this.firstMessage = '',
    this.alternateGreetings = const [],
    this.greetingSeeds = const [],
    this.scenario = '',
    this.systemPrompt = '',
    this.defaultMemberRealismState = '{}',
    this.baselineRealismState = '{}',
    Map<String, String>? characterSystemPrompts,
    this.worldIds = const [],
    this.loreWorldIds,
    this.groupLorebook = '',
    this.inheritCharacterLorebooks = false,
    this.chaosModeEnabled = false,
    this.chaosNsfwEnabled = false,
    this.personality = '',
    this.postHistoryInstructions = '',
    this.mesExample = '',
    this.tags = const [],
    this.storyStartDate,
    this.storyStartTime,
    this.realismVerificationEnabled = false,
    this.realismVerificationStrictness = 3,
    this.realismVerificationMaxReprocesses = 1,
    this.needsDirectorAuthority = false,
    Map<String, MemberAuthorNote>? characterAuthorNotes,
  }) : characterSystemPrompts = characterSystemPrompts ?? {},
       characterAuthorNotes = characterAuthorNotes ?? {};

  List<String> get allGreetings {
    final greetings = <String>[
      if (firstMessage.trim().isNotEmpty) firstMessage,
      ...alternateGreetings.where((g) => g.trim().isNotEmpty),
    ];
    return greetings;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (stableId != null) 'stable_id': stableId,
      'name': name,
      'turn_order': turnOrder.name,
      'auto_advance': autoAdvance,
      'director_mode': directorMode,
      'first_message': firstMessage,
      'alternate_greetings': alternateGreetings,
      'greeting_seeds': [for (final s in compactGreetingSeeds(greetingSeeds)) s?.toJson()],
      'scenario': scenario,
      'system_prompt': systemPrompt,
      'default_member_realism_state': defaultMemberRealismState,
      'baseline_realism_state': baselineRealismState,
      'character_system_prompts': characterSystemPrompts,
      'world_ids': worldIds,
      if (loreWorldIds != null) 'lore_world_ids': loreWorldIds,
      'group_lorebook': groupLorebook,
      'inherit_character_lorebooks': inheritCharacterLorebooks,
      'chaos_mode_enabled': chaosModeEnabled,
      'chaos_nsfw_enabled': chaosNsfwEnabled,
      'personality': personality,
      'post_history_instructions': postHistoryInstructions,
      'mes_example': mesExample,
      'tags': tags,
      'story_start_date': storyStartDate,
      'story_start_time': storyStartTime,
      'realism_verification_enabled': realismVerificationEnabled,
      'realism_verification_strictness': realismVerificationStrictness,
      'realism_verification_max_reprocesses': realismVerificationMaxReprocesses,
      'needs_director_authority': needsDirectorAuthority,
      'character_author_notes': {for (final e in characterAuthorNotes.entries) e.key: e.value.toJson()},
    };
  }

  factory GroupChat.fromJson(Map<String, dynamic> json) {
    final rawCharPrompts = json['character_system_prompts'];
    final charPrompts = (rawCharPrompts is Map)
        ? rawCharPrompts.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()))
        : <String, String>{};

    final rawWorldIds = json['world_ids'];
    final worldIdsList = (rawWorldIds is List) ? rawWorldIds.map((e) => e.toString()).toList() : <String>[];

    final rawLore = json['lore_world_ids'];
    final loreList = (rawLore is List) ? rawLore.map((e) => e.toString()).toList() : null;

    final pairedOpening = compactGreetingPairs(
      greetingSlotsFromRaw(json['alternate_greetings']),
      parseGreetingSeeds(json['greeting_seeds']),
    );

    return GroupChat(
      id: json['id'] ?? '',
      stableId: (json['stable_id'] is String && (json['stable_id'] as String).trim().isNotEmpty)
          ? (json['stable_id'] as String).trim()
          : null,
      name: json['name'] ?? 'Group Chat',
      turnOrder: TurnOrder.values.firstWhere((e) => e.name == json['turn_order'], orElse: () => TurnOrder.roundRobin),
      autoAdvance: json['auto_advance'] ?? false,
      directorMode: json['director_mode'] ?? false,
      firstMessage: json['first_message'] ?? '',
      alternateGreetings: pairedOpening.greetings,
      greetingSeeds: pairedOpening.seeds,
      scenario: json['scenario'] ?? '',
      systemPrompt: json['system_prompt'] ?? '',
      defaultMemberRealismState: json['default_member_realism_state'] ?? '{}',
      baselineRealismState: json['baseline_realism_state'] ?? '{}',
      characterSystemPrompts: charPrompts,
      worldIds: worldIdsList,
      loreWorldIds: loreList,
      groupLorebook: json['group_lorebook'] ?? '',
      inheritCharacterLorebooks: json['inherit_character_lorebooks'] ?? false,
      chaosModeEnabled: json['chaos_mode_enabled'] ?? false,
      chaosNsfwEnabled: json['chaos_nsfw_enabled'] ?? false,
      personality: json['personality'] ?? '',
      postHistoryInstructions: json['post_history_instructions'] ?? '',
      mesExample: json['mes_example'] ?? '',
      tags: json['tags'] is List ? [for (final t in json['tags'] as List) t.toString()] : const [],
      storyStartDate: json['story_start_date'] as String?,
      storyStartTime: json['story_start_time'] as String?,
      realismVerificationEnabled: json['realism_verification_enabled'] ?? false,
      realismVerificationStrictness: (json['realism_verification_strictness'] as num?)?.toInt() ?? 3,
      realismVerificationMaxReprocesses: (json['realism_verification_max_reprocesses'] as num?)?.toInt() ?? 1,
      needsDirectorAuthority: json['needs_director_authority'] ?? false,
      characterAuthorNotes: MemberAuthorNote.parseAll(json['character_author_notes']),
    );
  }
}
