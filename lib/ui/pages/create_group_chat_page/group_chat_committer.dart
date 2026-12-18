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

import 'package:front_porch_ai/models/zonos_accent.dart';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart' as db;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'create_group_chat_page.dart';

class GroupChatCommitter {
  const GroupChatCommitter({required this.repo, required this.groupRepo, required this.storage, required this.database});

  final CharacterRepository repo;
  final GroupChatRepository groupRepo;
  final StorageService storage;
  final db.AppDatabase database;

  Future<GroupChat> commit(GroupWizardDraft d, String name, TtsService tts) {
    final members = d.members.toList();
    final picks = {for (final source in members) source: memberVoiceFromPick(d.characterVoices, d.stableId(source), source)};
    final changed = [
      for (final source in members)
        if (picks[source] != source.ttsVoice) picks[source],
    ];
    Future<GroupChat> save() => _commit(d, name, members, picks);
    return changed.isEmpty ? save() : tts.voiceCreation.withAssignments(changed, save);
  }

  Future<GroupChat> _commit(GroupWizardDraft d, String name, List<CharacterCard> members, Map<CharacterCard, String?> picks) async {
    final charPrompts = <String, String>{};
    final memberIdMap = <String, String>{}; // source stableId → member mid
    final seeds = <String, Map<String, dynamic>>{};

    final lb = Lorebook(entries: List.from(d.groupLoreEntries));
    final groupLoreJson = jsonEncode(lb.toJson());

    String baselineJson = '{}';
    String defaultMemberJson = '{}';

    final groupId = 'group_${DateTime.now().millisecondsSinceEpoch}';

    for (final source in members) {
      final mid = const Uuid().v4();
      final avDir = Directory(p.join(storage.groupsDir.path, groupId, 'avatars'));
      await avDir.create(recursive: true);

      await repo.duplicateCharacter(source, targetDirOverride: avDir.path, forcedBasename: mid, skipLibraryInsert: true);

      final id = d.stableId(source);
      memberIdMap[id] = mid;
      final promptCtrl = d.characterSystemPrompts[id];
      if (promptCtrl != null && promptCtrl.text.trim().isNotEmpty) {
        charPrompts[mid] = promptCtrl.text.trim();
      }
      final seed = seeds[id] = groupMemberStartingSeed(source.frontPorchExtensions, d.memberRealismSeeds[id] ?? const {});
      final memberFp = groupMemberExtensions(source, seed, realismEnabled: d.realismEnabled, startsAway: d.characterStartsAway[id]);

      final raw = groupZonosExtensions(source, id, d.characterAccents);
      await database.insertGroupMember(
        db.GroupMembersCompanion(
          id: Value(mid),
          groupId: Value(groupId),
          name: Value(source.name),
          description: Value(source.description),
          personality: Value(source.personality),
          scenario: Value(source.scenario),
          firstMessage: Value(source.firstMessage),
          mesExample: Value(source.mesExample),
          systemPrompt: Value(source.systemPrompt),
          postHistoryInstructions: Value(source.postHistoryInstructions),
          alternateGreetings: Value(jsonEncode(source.alternateGreetings)),
          tags: Value(jsonEncode(source.tags)),
          avatarFilename: Value('$mid.png'),
          ttsVoice: Value(picks[source]),
          lorebook: Value(source.lorebook != null ? jsonEncode(source.lorebook!.toJson()) : null),
          worldNames: Value(jsonEncode(source.allWorldNames)),
          frontPorchExtensions: Value(
            memberFp != null ? jsonEncode(memberFp.toJson()) : (source.frontPorchExtensions != null ? jsonEncode(source.frontPorchExtensions!.toJson()) : null),
          ),
          rawExtensions: Value(raw == null ? null : jsonEncode(raw)),
          memberState: Value(GroupMember.encodeProvenance(originStableId: source.stableGroupId, originLibraryDbId: source.dbId)),
        ),
      );
    }

    if (d.realismEnabled) {
      final blobs = buildGroupRealismBlobs(
        seeds: remapSeedsToMemberIds(seeds, memberIdMap),
        needsEnabled: d.needsSimEnabled,
        afterglowEnabled: d.afterglowEnabled,
        pocketsEnabled: d.pocketsEnabled,
        timeOfDay: d.globalTimeOfDay,
        dayCount: d.globalDayCount,
        storyStartDate: d.globalStoryStartDate,
        storyStartTime: d.globalStoryStartTime,
        alternateGreetings: d.altGreetings,
        greetingSeeds: d.altGreetingSeeds,
      );
      defaultMemberJson = blobs.defaultMemberJson;
      baselineJson = blobs.baselineJson;
    } else if (!d.pocketsEnabled) {
      defaultMemberJson = withGroupPockets(defaultMemberJson, false);
    }

    final group = GroupChat(
      id: groupId,
      name: name,
      turnOrder: d.turnOrder,
      autoAdvance: d.autoAdvance,
      directorMode: d.directorMode,
      firstMessage: d.firstMessageController.text.trim(),
      alternateGreetings: List.from(d.altGreetings),
      greetingSeeds: List.from(d.altGreetingSeeds),
      scenario: d.scenarioController.text.trim(),
      characterSystemPrompts: charPrompts,
      worldIds: d.worldChoice.fields.worldIds,
      loreWorldIds: d.worldChoice.fields.loreWorldIds,
      groupLorebook: groupLoreJson,
      inheritCharacterLorebooks: d.inheritCharacterLorebooks,
      chaosModeEnabled: d.chaosModeEnabled,
      chaosNsfwEnabled: d.chaosNsfwEnabled,
      baselineRealismState: baselineJson,
      defaultMemberRealismState: defaultMemberJson,
    );

    await groupRepo.save(group);
    await moveGroupSeedsOntoMembers(database, group.id, defaultMemberJson);

    return group;
  }
}
