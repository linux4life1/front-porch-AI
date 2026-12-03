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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/group_chat.dart' show MemberAuthorNote;

class GroupCard {
  final String name;
  final List<CharacterCard> members;

  final List<Map<String, dynamic>> rawMemberData;

  final String turnOrder; // 'roundRobin' or 'random'
  final bool autoAdvance;
  final bool directorMode;
  final String firstMessage;
  final String scenario;
  final String systemPrompt;

  final Map<String, String> characterSystemPrompts;

  final String? groupLorebook;

  final List<String> worldIds;

  final List<String> worldNames;

  final List<String>? loreWorldIds;

  final bool inheritCharacterLorebooks;

  final bool chaosModeEnabled;
  final bool chaosNsfwEnabled;

  final String personality;
  final String postHistoryInstructions;
  final String mesExample;
  final List<String> tags;
  final String? storyStartDate;
  final String? storyStartTime;
  final bool realismVerificationEnabled;
  final int realismVerificationStrictness;
  final int realismVerificationMaxReprocesses;
  final bool needsDirectorAuthority;
  final Map<String, MemberAuthorNote> characterAuthorNotes;

  final String baselineRealismState;

  final String defaultMemberRealismState;

  final Map<String, List<Map<String, dynamic>>> memberObjectives;

  final Map<String, dynamic>? extensions;

  GroupCard({
    required this.name,
    required this.members,
    List<Map<String, dynamic>>? rawMemberData,
    required this.turnOrder,
    this.autoAdvance = false,
    this.directorMode = false,
    this.firstMessage = '',
    this.scenario = '',
    this.systemPrompt = '',
    Map<String, String>? characterSystemPrompts,
    this.groupLorebook,
    List<String>? worldIds,
    List<String>? worldNames,
    this.loreWorldIds,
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
    this.characterAuthorNotes = const {},
    this.baselineRealismState = '{}',
    this.defaultMemberRealismState = '{}',
    this.memberObjectives = const {},
    this.extensions,
  }) : rawMemberData = rawMemberData ?? members.map((c) => c.toJson()).toList(),
       characterSystemPrompts = characterSystemPrompts ?? {},
       worldIds = worldIds ?? [],
       worldNames = worldNames ?? [];

  Map<String, dynamic> toJson() {
    final result = <String, dynamic>{
      'name': name,
      'members': members.map((c) => c.toJson()).toList(),
      'turn_order': turnOrder,
      'auto_advance': autoAdvance,
      'director_mode': directorMode,
      'first_message': firstMessage,
      'scenario': scenario,
      'system_prompt': systemPrompt,
    };
    if (characterSystemPrompts.isNotEmpty) {
      result['character_system_prompts'] = characterSystemPrompts;
    }
    if (groupLorebook != null && groupLorebook!.isNotEmpty) {
      result['group_lorebook'] = groupLorebook;
    }
    if (worldIds.isNotEmpty) {
      result['world_ids'] = worldIds;
    }
    if (worldNames.isNotEmpty) {
      result['world_names'] = worldNames;
    }
    if (loreWorldIds != null) {
      result['lore_world_ids'] = loreWorldIds;
    }
    result['inherit_character_lorebooks'] = inheritCharacterLorebooks;

    result['chaos_mode_enabled'] = chaosModeEnabled;
    result['chaos_nsfw_enabled'] = chaosNsfwEnabled;

    if (personality.isNotEmpty) result['personality'] = personality;
    if (postHistoryInstructions.isNotEmpty) {
      result['post_history_instructions'] = postHistoryInstructions;
    }
    if (mesExample.isNotEmpty) result['mes_example'] = mesExample;
    if (tags.isNotEmpty) result['tags'] = tags;
    if (storyStartDate != null) result['story_start_date'] = storyStartDate;
    if (storyStartTime != null) result['story_start_time'] = storyStartTime;
    if (realismVerificationEnabled) {
      result['realism_verification_enabled'] = true;
      result['realism_verification_strictness'] = realismVerificationStrictness;
      result['realism_verification_max_reprocesses'] = realismVerificationMaxReprocesses;
    }
    if (needsDirectorAuthority) result['needs_director_authority'] = true;
    if (characterAuthorNotes.isNotEmpty) {
      result['character_author_notes'] = {for (final e in characterAuthorNotes.entries) e.key: e.value.toJson()};
    }

    if (baselineRealismState.isNotEmpty && baselineRealismState != '{}') {
      result['baseline_realism_state'] = baselineRealismState;
    }

    if (defaultMemberRealismState.isNotEmpty && defaultMemberRealismState != '{}') {
      result['default_member_realism_state'] = defaultMemberRealismState;
    }

    if (memberObjectives.isNotEmpty) {
      result['member_objectives'] = memberObjectives;
    }

    if (extensions != null && extensions!.isNotEmpty) {
      result['extensions'] = extensions;
      if (extensions!.containsKey('realism_state')) {
        result['realism_state'] = extensions!['realism_state'];
      }
    }

    if (rawMemberData.isNotEmpty) {
      result['raw_member_data'] = rawMemberData;
    }

    return result;
  }

  factory GroupCard.fromJson(Map<String, dynamic> json) {
    String str(Object? v, String fallback) => v is String ? v : fallback;
    bool flag(Object? v, bool fallback) => v is bool ? v : fallback;
    List<dynamic> list(Object? v) => v is List ? v : const [];

    final rawMembers = list(
      json['members'],
    ).whereType<Map<String, dynamic>>().map((e) => Map<String, dynamic>.from(e)).toList();

    final suppliedRaw = list(
      json['raw_member_data'],
    ).whereType<Map<String, dynamic>>().map((e) => Map<String, dynamic>.from(e)).toList();
    final effectiveRaw = suppliedRaw.isNotEmpty ? suppliedRaw : rawMembers;

    final members = rawMembers.map((m) {
      final data = m['data'] is Map ? Map<String, dynamic>.from(m['data']) : m;
      final nested = data['data'];
      return CharacterCard(name: str(data['name'] ?? (nested is Map ? nested['name'] : null), 'Unknown'));
    }).toList();

    Map<String, String> charPrompts = {};
    final rawPrompts = json['character_system_prompts'];
    if (rawPrompts is Map) {
      charPrompts = rawPrompts.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
    }

    final worldIds = list(json['world_ids']).map((e) => e.toString()).toList();
    final worldNames = list(json['world_names']).map((e) => e.toString()).toList();
    final rawLore = json['lore_world_ids'];
    final loreWorldIds = rawLore is List ? rawLore.map((e) => e.toString()).toList() : null;

    return GroupCard(
      name: str(json['name'], 'Group'),
      members: members,
      rawMemberData: effectiveRaw,
      turnOrder: str(json['turn_order'], 'roundRobin'),
      autoAdvance: flag(json['auto_advance'], false),
      directorMode: flag(json['director_mode'], false),
      firstMessage: str(json['first_message'], ''),
      scenario: str(json['scenario'], ''),
      systemPrompt: str(json['system_prompt'], ''),
      characterSystemPrompts: charPrompts,
      groupLorebook: json['group_lorebook']?.toString(),
      worldIds: worldIds,
      worldNames: worldNames,
      loreWorldIds: loreWorldIds,
      inheritCharacterLorebooks: flag(json['inherit_character_lorebooks'], false),
      chaosModeEnabled: flag(json['chaos_mode_enabled'], false),
      chaosNsfwEnabled: flag(json['chaos_nsfw_enabled'], false),
      personality: str(json['personality'], ''),
      postHistoryInstructions: str(json['post_history_instructions'], ''),
      mesExample: str(json['mes_example'], ''),
      tags: list(json['tags']).map((e) => e.toString()).toList(),
      storyStartDate: json['story_start_date']?.toString(),
      storyStartTime: json['story_start_time']?.toString(),
      realismVerificationEnabled: flag(json['realism_verification_enabled'], false),
      realismVerificationStrictness: (json['realism_verification_strictness'] as num?)?.toInt() ?? 3,
      realismVerificationMaxReprocesses: (json['realism_verification_max_reprocesses'] as num?)?.toInt() ?? 1,
      needsDirectorAuthority: flag(json['needs_director_authority'], false),
      characterAuthorNotes: MemberAuthorNote.parseAll(json['character_author_notes']),
      baselineRealismState: json['baseline_realism_state']?.toString() ?? '{}',
      defaultMemberRealismState: json['default_member_realism_state']?.toString() ?? '{}',
      memberObjectives: (json['member_objectives'] is Map)
          ? (json['member_objectives'] as Map).map(
              (k, v) => MapEntry(k.toString(), list(v).whereType<Map>().map(Map<String, dynamic>.from).toList()),
            )
          : const {},
      extensions: json['extensions'] is Map ? Map<String, dynamic>.from(json['extensions']) : null,
    );
  }
}
