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

import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/group_member_values.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GroupChatRepository extends ChangeNotifier {
  final StorageService _storageService;
  AppDatabase _db;
  final List<GroupChat> _groups = [];

  List<GroupChat> get groups => List.unmodifiable(_groups);

  GroupChatRepository(this._storageService, this._db) {
    _load();
  }

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  Future<void> _load() async {
    await _storageService.initialized;
    _groups.clear();

    try {
      final dbGroups = await _db.getAllGroups();
      for (final g in dbGroups) {
        List<String> worldIdList = [];
        try {
          final decodedWorlds = jsonDecode(g.worldIds);
          if (decodedWorlds is List) {
            worldIdList = decodedWorlds.map((e) => e.toString()).toList();
          }
        } catch (_) {
          /* no-op */
        }

        List<String>? loreList;
        final rawLore = g.loreWorldIds;
        if (rawLore != null) {
          try {
            final decoded = jsonDecode(rawLore);
            if (decoded is List) {
              loreList = decoded.map((e) => e.toString()).toList();
            }
          } catch (e) {
            debugPrint('Group ${g.id}: unreadable lore_world_ids: $e');
          }
        }

        _groups.add(
          GroupChat(
            id: g.id,
            stableId: g.stableId,
            name: g.name,
            turnOrder: TurnOrder.values.firstWhere((e) => e.name == g.turnOrder, orElse: () => TurnOrder.roundRobin),
            autoAdvance: g.autoAdvance,
            directorMode: g.directorMode,
            firstMessage: g.firstMessage,
            alternateGreetings: parseGroupAlternateGreetings(g.defaultMemberRealismState),
            greetingSeeds: parseGroupGreetingSeeds(g.defaultMemberRealismState),
            scenario: g.scenario,
            systemPrompt: g.systemPrompt,
            defaultMemberRealismState: g.defaultMemberRealismState,
            characterSystemPrompts: _promptsOf(g.characterSystemPrompts),
            chaosModeEnabled: g.chaosModeEnabled,
            chaosNsfwEnabled: g.chaosNsfwEnabled,
            groupLorebook: g.groupLorebook,
            worldIds: worldIdList,
            loreWorldIds: loreList,
            inheritCharacterLorebooks: g.inheritCharacterLorebooks,
            baselineRealismState: g.baselineRealismState,
            personality: g.personality,
            postHistoryInstructions: g.postHistoryInstructions,
            mesExample: g.mesExample,
            tags: _tagsOf(g.tags),
            storyStartDate: g.storyStartDate,
            storyStartTime: g.storyStartTime,
            realismVerificationEnabled: g.realismVerificationEnabled,
            realismVerificationStrictness: g.realismVerificationStrictness,
            realismVerificationMaxReprocesses: g.realismVerificationMaxReprocesses,
            needsDirectorAuthority: g.needsDirectorAuthority,
            characterAuthorNotes: _notesOf(g.characterAuthorNotes),
          ),
        );
      }
    } catch (e) {
      debugPrint('Failed to load groups from DB: $e');
    }

    notifyListeners();
  }

  static List<String> _tagsOf(String raw) {
    try {
      final d = jsonDecode(raw);
      if (d is List) return [for (final t in d) t.toString()];
    } catch (e) {
      debugPrint('Group tags unreadable, read as none: $e');
    }
    return const [];
  }

  static Map<String, String> _promptsOf(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
    } on FormatException {
      // Legacy groups may have an empty string here.
    }
    return {};
  }

  static Map<String, MemberAuthorNote> _notesOf(String raw) {
    try {
      return MemberAuthorNote.parseAll(jsonDecode(raw));
    } catch (e) {
      debugPrint('Group author notes unreadable, read as none: $e');
      return {};
    }
  }

  static String _notesJson(GroupChat g) => jsonEncode({for (final e in g.characterAuthorNotes.entries) e.key: e.value.toJson()});

  static String? _loreJson(GroupChat g) => g.loreWorldIds == null ? null : jsonEncode(g.loreWorldIds);

  /// Write the private fields in the member card transaction. Publish to the
  /// open chat and repository only after the outer transaction commits.
  Future<VoidCallback> stageMemberValues(GroupChat group, String memberId, GroupMemberValues values) async {
    final row = await _db.getGroupById(group.id);
    if (row == null || row.deletedAt != null) throw StateError('This group is no longer available.');
    final stored = GroupChat(
      id: group.id,
      name: row.name,
      characterSystemPrompts: _promptsOf(row.characterSystemPrompts),
      characterAuthorNotes: _notesOf(row.characterAuthorNotes),
      defaultMemberRealismState: row.defaultMemberRealismState,
    );
    final current = groupMemberValuesOf(stored, memberId);
    if (current != values && current != groupMemberValuesOf(group, memberId)) {
      throw StateError('The group member’s notes changed. Reopen the editor before saving.');
    }
    applyGroupMemberValues(stored, memberId, values);
    await _db.updateGroup(
      GroupsCompanion(
        id: Value(group.id),
        characterSystemPrompts: Value(jsonEncode(stored.characterSystemPrompts)),
        characterAuthorNotes: Value(_notesJson(stored)),
        defaultMemberRealismState: Value(stored.defaultMemberRealismState),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return () {
      applyGroupMemberValues(group, memberId, values);
      final cached = getById(group.id);
      if (cached != null && !identical(cached, group)) applyGroupMemberValues(cached, memberId, values);
      notifyListeners();
    };
  }

  Future<void> reload() async {
    await _load();
  }

  Future<void> save(GroupChat group) async {
    final existing = await _db.getGroupById(group.id);

    final patchedBlob = withGroupOpeningAlts(group.defaultMemberRealismState, alternateGreetings: group.alternateGreetings, greetingSeeds: group.greetingSeeds);
    group.defaultMemberRealismState = patchedBlob;
    group.alternateGreetings = parseGroupAlternateGreetings(patchedBlob);
    group.greetingSeeds = parseGroupGreetingSeeds(patchedBlob);
    final companion = GroupsCompanion(
      id: Value(group.id),
      stableId: Value(group.stableId),
      name: Value(group.name),
      characterIds: const Value('[]'),
      turnOrder: Value(group.turnOrder.name),
      autoAdvance: Value(group.autoAdvance),
      directorMode: Value(group.directorMode),
      firstMessage: Value(group.firstMessage),
      scenario: Value(group.scenario),
      systemPrompt: Value(group.systemPrompt),
      defaultMemberRealismState: Value(patchedBlob),
      characterSystemPrompts: Value(jsonEncode(group.characterSystemPrompts)),
      chaosModeEnabled: Value(group.chaosModeEnabled),
      chaosNsfwEnabled: Value(group.chaosNsfwEnabled),
      groupLorebook: Value(group.groupLorebook),
      worldIds: Value(jsonEncode(group.worldIds)),
      loreWorldIds: Value(_loreJson(group)),
      inheritCharacterLorebooks: Value(group.inheritCharacterLorebooks),
      baselineRealismState: Value(group.baselineRealismState),
      personality: Value(group.personality),
      postHistoryInstructions: Value(group.postHistoryInstructions),
      mesExample: Value(group.mesExample),
      tags: Value(jsonEncode(group.tags)),
      storyStartDate: Value(group.storyStartDate),
      storyStartTime: Value(group.storyStartTime),
      realismVerificationEnabled: Value(group.realismVerificationEnabled),
      realismVerificationStrictness: Value(group.realismVerificationStrictness),
      realismVerificationMaxReprocesses: Value(group.realismVerificationMaxReprocesses),
      needsDirectorAuthority: Value(group.needsDirectorAuthority),
      characterAuthorNotes: Value(_notesJson(group)),
      updatedAt: Value(DateTime.now()),
    );

    if (existing != null) {
      await _db.updateGroup(companion);
    } else {
      await _db.insertGroup(
        GroupsCompanion.insert(
          id: group.id,
          stableId: Value(group.stableId),
          name: group.name,
          characterIds: const Value('[]'), // legacy dead column (decoupled members in group_members)
          turnOrder: Value(group.turnOrder.name),
          autoAdvance: Value(group.autoAdvance),
          directorMode: Value(group.directorMode),
          firstMessage: Value(group.firstMessage),
          scenario: Value(group.scenario),
          systemPrompt: Value(group.systemPrompt),
          defaultMemberRealismState: Value(patchedBlob),
          characterSystemPrompts: Value(jsonEncode(group.characterSystemPrompts)),
          chaosModeEnabled: Value(group.chaosModeEnabled),
          chaosNsfwEnabled: Value(group.chaosNsfwEnabled),
          groupLorebook: Value(group.groupLorebook),
          worldIds: Value(jsonEncode(group.worldIds)),
          loreWorldIds: Value(_loreJson(group)),
          inheritCharacterLorebooks: Value(group.inheritCharacterLorebooks),
          baselineRealismState: Value(group.baselineRealismState),
          personality: Value(group.personality),
          postHistoryInstructions: Value(group.postHistoryInstructions),
          mesExample: Value(group.mesExample),
          tags: Value(jsonEncode(group.tags)),
          storyStartDate: Value(group.storyStartDate),
          storyStartTime: Value(group.storyStartTime),
          realismVerificationEnabled: Value(group.realismVerificationEnabled),
          realismVerificationStrictness: Value(group.realismVerificationStrictness),
          realismVerificationMaxReprocesses: Value(group.realismVerificationMaxReprocesses),
          needsDirectorAuthority: Value(group.needsDirectorAuthority),
          characterAuthorNotes: Value(_notesJson(group)),
        ),
      );
    }

    final idx = _groups.indexWhere((g) => g.id == group.id);
    if (idx >= 0) {
      _groups[idx] = group;
    } else {
      _groups.add(group);
    }
    notifyListeners();
  }

  Future<String> ensureStableId(GroupChat group) async {
    final existing = group.stableId?.trim();
    if (existing != null && existing.isNotEmpty) return existing;
    final id = const Uuid().v4();
    group.stableId = id;
    await save(group);
    return id;
  }

  Future<void> delete(String groupId) async {
    await _db.deleteGroupById(groupId);
    _groups.removeWhere((g) => g.id == groupId);

    try {
      final gDir = Directory(path.join(_storageService.groupsDir.path, groupId));
      if (await gDir.exists()) {
        await gDir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('[GroupRepo] Best-effort delete of private group dir $groupId failed (non-fatal): $e');
    }

    notifyListeners();
  }

  GroupChat? getById(String id) {
    return _groups.where((g) => g.id == id).firstOrNull;
  }

  Future<List<GroupMember>> getMembersForGroup(String groupId) async {
    await _storageService.initialized;
    try {
      final rows = await _db.getGroupMembers(groupId);
      return rows.map(GroupMember.fromRow).toList();
    } catch (e) {
      debugPrint('Failed to load group members for $groupId: $e');
      return [];
    }
  }

  Future<List<File>> getMemberAvatarFiles(String groupId) async {
    final rows = await getMembersForGroup(groupId);
    final files = <File>[];
    for (final m in rows) {
      if (m.avatarFilename == null) continue;
      files.add(File(path.join(_storageService.groupsDir.path, groupId, 'avatars', m.avatarFilename!)));
    }
    return files;
  }
}
