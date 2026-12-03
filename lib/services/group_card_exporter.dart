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

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/objective_origin.dart';
import 'package:front_porch_ai/services/group_card_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/utils/group_stable_id.dart';

class GroupCardExporter {
  GroupCardExporter(this._groups, this._storage, this._db, [this._worlds]);

  final GroupChatRepository _groups;
  final StorageService _storage;
  final AppDatabase _db;
  final WorldRepository? _worlds;

  Future<GroupCard?> buildGroupCard(GroupChat group) async {
    final members = await _groups.getMembersForGroup(group.id);
    if (members.isEmpty) return null;

    await _groups.ensureStableId(group);

    final memberCards = <CharacterCard>[];
    for (final m in members) {
      String? resolvedPath;
      if (m.avatarFilename != null) {
        final candidate = p.join(_storage.groupsDir.path, group.id, 'avatars', m.avatarFilename!);
        if (await File(candidate).exists()) resolvedPath = candidate;
      }
      memberCards.add(m.toCharacterCard(resolvedImagePath: resolvedPath ?? ''));
    }

    final memberObjectives = <String, List<Map<String, dynamic>>>{};
    final rawMembersWithAvatars = <Map<String, dynamic>>[];
    for (var i = 0; i < memberCards.length; i++) {
      final card = memberCards[i];
      final m = members[i];
      final raw = Map<String, dynamic>.from(card.toJson());

      String? stableIdForRemap;
      var hasRealAvatar = false;
      if (card.imagePath != null && card.imagePath!.isNotEmpty) {
        try {
          stableIdForRemap = p.basenameWithoutExtension(card.imagePath!);
          final imageFile = File(card.imagePath!);
          if (await imageFile.exists()) {
            raw['avatar_base64'] = base64Encode(await imageFile.readAsBytes());
            hasRealAvatar = true;
          }
        } catch (_) {
          /* no-op */
        }
      }

      if (!hasRealAvatar) {
        try {
          final bytes = await V2CardService().encodeCharacterCardToPngBytes(card, null);
          raw['avatar_base64'] = base64Encode(bytes);
        } catch (_) {
          /* no-op */
        }
        stableIdForRemap ??= m.id;
      }

      if (stableIdForRemap != null && stableIdForRemap.isNotEmpty) {
        raw['_original_stable_id'] = stableIdForRemap;
      }

      try {
        final storeId = groupMemberStoreId(card);
        var objs = await _db.getObjectivesForCharacter(storeId);
        if (objs.isEmpty && card.stableGroupId != storeId) {
          objs = await _db.getObjectivesForCharacter(card.stableGroupId);
        }
        if (objs.isNotEmpty) {
          final key = stableIdForRemap ?? storeId;
          memberObjectives[key] = objs
              .map(
                (o) => {
                  'objective': o.objective,
                  'tasks': o.tasks,
                  'isPrimary': o.isPrimary,
                  'active': o.active,
                  'checkFrequency': o.checkFrequency,
                  'injectionDepth': o.injectionDepth,
                  'origin': objectiveOrigin(o),
                },
              )
              .toList();
        }
      } catch (_) {
        /* no-op */
      }

      final originLibStableId = m.originStableId;
      if (originLibStableId != null && originLibStableId.isNotEmpty) {
        raw['_origin_library_stable_id'] = originLibStableId;
      }

      rawMembersWithAvatars.add(raw);
    }

    final worldIds = group.worldIds;
    final worldNames = <String>[];
    final worlds = _worlds;
    if (worlds != null) {
      for (final ref in worldIds) {
        final w = worlds.resolveWorld(ref);
        if (w != null) {
          worldNames.add(w.name);
        }
      }
    }

    return GroupCard(
      name: group.name,
      members: memberCards,
      rawMemberData: rawMembersWithAvatars,
      turnOrder: group.turnOrder.name,
      autoAdvance: group.autoAdvance,
      directorMode: group.directorMode,
      firstMessage: group.firstMessage,
      scenario: group.scenario,
      systemPrompt: group.systemPrompt,
      characterSystemPrompts: group.characterSystemPrompts,
      chaosModeEnabled: group.chaosModeEnabled,
      chaosNsfwEnabled: group.chaosNsfwEnabled,
      personality: group.personality,
      postHistoryInstructions: group.postHistoryInstructions,
      mesExample: group.mesExample,
      tags: group.tags,
      storyStartDate: group.storyStartDate,
      storyStartTime: group.storyStartTime,
      realismVerificationEnabled: group.realismVerificationEnabled,
      realismVerificationStrictness: group.realismVerificationStrictness,
      realismVerificationMaxReprocesses: group.realismVerificationMaxReprocesses,
      needsDirectorAuthority: group.needsDirectorAuthority,
      characterAuthorNotes: group.characterAuthorNotes,
      groupLorebook: group.groupLorebook,
      worldIds: worldIds,
      worldNames: worldNames,
      loreWorldIds: group.loreWorldIds,
      inheritCharacterLorebooks: group.inheritCharacterLorebooks,
      baselineRealismState: group.baselineRealismState,
      defaultMemberRealismState: group.defaultMemberRealismState,
      memberObjectives: memberObjectives,
      extensions: _buildExtensions(group),
    );
  }

  Future<bool> exportToFile(GroupChat group, String outputPath) async {
    final card = await buildGroupCard(group);
    if (card == null) return false;
    await GroupCardService().saveGroupCardAsPng(card, outputPath);
    return true;
  }

  Map<String, dynamic>? _buildExtensions(GroupChat group) {
    final hasBaseline = group.baselineRealismState.isNotEmpty && group.baselineRealismState != '{}';
    final hasDefault = group.defaultMemberRealismState.isNotEmpty && group.defaultMemberRealismState != '{}';

    final map = <String, dynamic>{};
    if (hasBaseline) {
      map['realism_state'] = jsonDecode(group.baselineRealismState);
      if (hasDefault) {
        map['default_member_realism_state'] = jsonDecode(group.defaultMemberRealismState);
      }
    } else if (hasDefault) {
      map['default_member_realism_state'] = jsonDecode(group.defaultMemberRealismState);
    }

    final withId = embedGroupStableId(map, group.stableId);
    return withId.isEmpty ? null : withId;
  }
}
