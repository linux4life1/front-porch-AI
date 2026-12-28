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

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/group_create_draft.dart';
import 'package:front_porch_ai/services/web/facade/group_editor_relay.dart';
import 'package:front_porch_ai/services/web/facade/group_draft_opening.dart';
import 'package:front_porch_ai/services/web/facade/group_member_edit.dart';
import 'package:front_porch_ai/services/web/facade/group_member_library.dart';
import 'package:front_porch_ai/services/web/facade/group_new_chats.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GroupFacade {
  GroupFacade(this._groups, this._storage, [this.repo, this.db, this.folders, this.worlds]);

  final WorldRepository? worlds;

  GroupDraftOpening? opening;

  late final GroupEditorRelay editor = GroupEditorRelay(_groups, _storage, db, repo);

  GroupMemberEdit? memberEdit;

  late final GroupNewChats newChats = GroupNewChats(_groups, db, worlds, _storage);

  final GroupChatRepository _groups;

  GroupChatRepository get groups => _groups;
  final StorageService _storage;

  final FolderService? folders;

  final CharacterRepository? repo;

  final AppDatabase? db;

  Future<List<Map<String, dynamic>>> list() async {
    final result = <Map<String, dynamic>>[];
    final unknown = <Future<bool>>[];
    for (final g in _groups.groups) {
      final members = await _groups.getMembersForGroup(g.id);
      result.add({
        'id': g.id,
        'name': g.name,
        'folderId': folders?.getFolderForGroup(g.id)?.id ?? '',
        'memberCount': members.length,
        'members': members.map((m) {
          final version = _memberAvatarVersion(g.id, m.avatarFilename);
          return {
            'id': m.id,
            'name': m.name,
            'hasAvatar': m.avatarFilename != null && m.avatarFilename!.isNotEmpty,
            'placeholderPortrait': _placeholderPortrait(g.id, m.avatarFilename, version, unknown),
            'avatarVersion': version,
          };
        }).toList(),
      });
    }
    if (unknown.isNotEmpty) {
      Future.wait(unknown).then((found) {
        if (found.contains(true)) onPlaceholderPortraitsFound?.call();
      });
    }
    return result;
  }

  void Function()? onPlaceholderPortraitsFound;

  bool _placeholderPortrait(String groupId, String? filename, int version, List<Future<bool>> unknown) {
    if (filename == null || filename.isEmpty || version == 0) return false;
    final file = File(p.join(_storage.groupsDir.path, groupId, 'avatars', filename));
    final known = PlaceholderPortraitProbe.known(file, version: version);
    if (known == null) {
      unknown.add(PlaceholderPortraitProbe.check(file, version: version));
    }
    return known ?? false;
  }

  int _memberAvatarVersion(String groupId, String? filename) {
    if (filename == null || filename.isEmpty) return 0;
    try {
      final f = File(p.join(_storage.groupsDir.path, groupId, 'avatars', filename));
      return f.existsSync() ? f.statSync().modified.millisecondsSinceEpoch : 0;
    } catch (_) {
      return 0;
    }
  }

  Map<String, dynamic>? worldsOf(String groupId) {
    final g = _groups.getById(groupId);
    if (g == null) return null;
    final w = worlds;
    final choice = w == null ? const GroupWorldChoice() : groupWorldChoiceIn(g, w);
    return {'settingId': choice.settingId, 'loreIds': choice.loreIds, 'legacyWorldCount': groupNeedsWorldSplitNotice(g) ? g.worldIds.length : 0};
  }

  GroupWorldChoice? _choiceFrom(Object? raw) {
    if (raw is! Map) return null;
    final w = worlds;
    bool known(Object? id) => id is String && w?.worldById(id) != null;
    final setting = raw['settingId'];
    final lore = raw['loreIds'];
    return GroupWorldChoice(
      settingId: known(setting) ? setting as String : null,
      loreIds: [
        if (lore is List)
          for (final id in lore)
            if (known(id) && id != setting) id as String,
      ],
    );
  }

  Future<Map<String, dynamic>?> createGroup(Map<String, dynamic> body, {VoiceCreation? creator}) async {
    final r = repo;
    final database = db;
    if (r == null || database == null) return null;

    final name = body['name']?.toString().trim() ?? '';
    final ids = body['memberIds'] is List ? (body['memberIds'] as List).map((e) => e.toString()).toList() : const <String>[];
    if (name.isEmpty || ids.length < 2) return null;

    final sources = <CharacterCard>[];
    for (final id in ids) {
      for (final c in r.characters) {
        if (c.dbId == id && !sources.any((s) => s.dbId == c.dbId)) {
          sources.add(c);
          break;
        }
      }
    }
    if (sources.length < 2) return null;

    final turnOrder = body['turnOrder']?.toString() == 'random' ? TurnOrder.random : TurnOrder.roundRobin;

    final draft = GroupCreateDraft.fromBody(body);
    final picks = {for (final source in sources) source: memberVoiceFromPick(draft.memberVoices, source.dbId!, source)};
    final changed = [
      for (final source in sources)
        if (picks[source] != source.ttsVoice) picks[source],
    ];
    Future<Map<String, dynamic>> save() async {
      final groupId = 'group_${DateTime.now().millisecondsSinceEpoch}';
      final avDir = Directory(p.join(_storage.groupsDir.path, groupId, 'avatars'));
      await avDir.create(recursive: true);

      final idMap = <String, String>{};
      for (final source in sources) {
        final raw = groupZonosExtensions(source, source.dbId!, draft.memberAccents);
        final mid = const Uuid().v4();
        idMap[source.dbId!] = mid;
        await r.duplicateCharacter(source, targetDirOverride: avDir.path, forcedBasename: mid, skipLibraryInsert: true);
        await database.insertGroupMember(
          GroupMembersCompanion(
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
            frontPorchExtensions: Value(draft.memberExtensionsJson(source)),
            rawExtensions: Value(raw == null ? null : jsonEncode(raw)),
            memberState: Value(GroupMember.encodeProvenance(originStableId: source.stableGroupId, originLibraryDbId: source.dbId)),
          ),
        );
      }

      final realism = draft.realismBlobs(sources, idMap);
      final where = (_choiceFrom(body['worlds']) ?? const GroupWorldChoice()).fields;
      await _groups.save(
        GroupChat(
          id: groupId,
          name: name,
          turnOrder: turnOrder,
          autoAdvance: draft.autoAdvance,
          directorMode: draft.directorMode,
          scenario: draft.scenario,
          firstMessage: draft.firstMessage,
          alternateGreetings: draft.greetings.greetings,
          greetingSeeds: draft.greetings.seeds,
          characterSystemPrompts: draft.promptsFor(idMap),
          groupLorebook: draft.lorebookJson,
          inheritCharacterLorebooks: draft.inheritCharacterLorebooks,
          chaosModeEnabled: draft.chaosModeEnabled,
          chaosNsfwEnabled: draft.chaosNsfwEnabled,
          defaultMemberRealismState: realism?.defaultMemberJson ?? '{}',
          baselineRealismState: realism?.baselineJson ?? '{}',
          worldIds: where.worldIds,
          loreWorldIds: where.loreWorldIds,
        ),
      );
      await moveGroupSeedsOntoMembers(database, groupId, realism?.defaultMemberJson ?? '{}');
      return {'id': groupId, 'name': name};
    }

    if (creator != null) return creator.withAssignments(changed, save);
    if (changed.any((id) => id?.startsWith('zonos-ref-') == true)) throw StateError('Could not check the selected voices. Choose another voice.');
    return save();
  }

  Future<bool> delete(String groupId) async {
    if (_groups.getById(groupId) == null) return false;
    await _groups.delete(groupId);
    return true;
  }

  Future<bool> updateSettings(String groupId, Map<String, dynamic> f) async {
    final g = _groups.getById(groupId);
    if (g == null) return false;
    if (f['name'] is String) g.name = f['name'] as String;
    if (f['systemPrompt'] is String) {
      g.systemPrompt = f['systemPrompt'] as String;
    }
    if (f['scenario'] is String) g.scenario = f['scenario'] as String;
    if (f['firstMessage'] is String) {
      g.firstMessage = f['firstMessage'] as String;
    }
    if (f['alternateGreetings'] is List || f.containsKey('greetingSeeds')) {
      final paired = compactGreetingPairs(
        f['alternateGreetings'] is List ? greetingSlotsFromRaw(f['alternateGreetings']) : g.alternateGreetings,
        f.containsKey('greetingSeeds') ? parseGreetingSeeds(f['greetingSeeds']) : const [],
      );
      if (f['alternateGreetings'] is List) {
        g.alternateGreetings = paired.greetings;
      }
      g.greetingSeeds = paired.seeds;
    }
    if (f['turnOrder'] is String) {
      g.turnOrder = f['turnOrder'] == 'random' ? TurnOrder.random : TurnOrder.roundRobin;
    }
    final prompts = f['characterSystemPrompts'];
    if (prompts is Map) {
      g.characterSystemPrompts
        ..clear()
        ..addAll(prompts.map((k, v) => MapEntry(k.toString(), v.toString())));
    }
    final chosen = _choiceFrom(f['worlds']);
    final w = worlds;
    if (chosen != null && w != null) {
      final saved = groupWorldFieldsToSave(storedWorldIds: g.worldIds, storedLoreWorldIds: g.loreWorldIds, chosen: chosen, asLoaded: groupWorldChoiceIn(g, w));
      g.worldIds = saved.worldIds;
      g.loreWorldIds = saved.loreWorldIds;
    }
    editor.apply(g, f);
    await _groups.save(g);
    return true;
  }

  Future<Map<String, dynamic>?> exportGroupCardBytes(String groupId) async {
    final database = db;
    if (database == null) return null;
    final group = _groups.getById(groupId);
    if (group == null) return null;
    final tmp = File(p.join(Directory.systemTemp.path, 'fpa_group_export_${DateTime.now().microsecondsSinceEpoch}.png'));
    try {
      final ok = await GroupCardExporter(_groups, _storage, database).exportToFile(group, tmp.path);
      if (!ok) return null;
      return {'name': group.name, 'bytes': await tmp.readAsBytes()};
    } finally {
      try {
        if (tmp.existsSync()) await tmp.delete();
      } catch (_) {
        /* no-op */
      }
    }
  }

  Future<int?> extractMembers(String groupId) async {
    final repository = repo;
    if (repository == null) return null;
    if (_groups.getById(groupId) == null) return null;
    return GroupMemberExtractor(_groups, _storage, repository, folders).extract(groupId);
  }

  Future<File?> memberAvatarFile(String groupId, String memberId) async {
    final members = await _groups.getMembersForGroup(groupId);
    final m = members.where((x) => x.id == memberId).firstOrNull;
    final filename = m?.avatarFilename;
    if (filename == null || filename.isEmpty) return null;
    final file = File(p.join(_storage.groupsDir.path, groupId, 'avatars', filename));
    return file.existsSync() ? file : null;
  }

  Future<Map<String, String>?> memberLibrary(String groupId, String memberId) =>
      memberLibraryCharacter(_groups, repo?.characters ?? const <CharacterCard>[], groupId, memberId);

  Future<Map<String, String>?> duplicate(String groupId) async {
    final d = db;
    if (d == null) return null;
    final id = await GroupDuplicator(db: d, groupsDir: _storage.groupsDir).duplicate(groupId);
    if (id == null) return null;
    await _groups.reload();
    await folders?.reload();
    return {'id': id, 'name': _groups.getById(id)?.name ?? ''};
  }
}
