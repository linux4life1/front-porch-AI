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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/web/util/util.dart';
import 'package:front_porch_ai/services/web/facade/character/character.dart';

class GroupMemberEdit {
  GroupMemberEdit(this._db, this._storage, this._chat, this._worlds, [this._groups]);

  final AppDatabase _db;
  final StorageService _storage;
  final ChatService? _chat;
  final WorldRepository? _worlds;
  final GroupChatRepository? _groups;

  // An open member is also the live chat card. Stage the form on a separate
  // instance until both the row and portrait have been written successfully.
  // The field writers replace lists, lorebooks and nested rule blocks.
  CharacterCard _stageMember(CharacterCard member) =>
      CharacterCard(
          dbId: member.dbId,
          name: member.name,
          title: member.title,
          description: member.description,
          personality: member.personality,
          scenario: member.scenario,
          firstMessage: member.firstMessage,
          mesExample: member.mesExample,
          systemPrompt: member.systemPrompt,
          postHistoryInstructions: member.postHistoryInstructions,
          alternateGreetings: member.alternateGreetings,
          tags: member.tags,
          imagePath: member.imagePath,
          folderId: member.folderId,
          lorebook: member.lorebook,
          worldNames: member.worldNames,
          loreWorldNames: member.loreWorldNames,
          ttsVoice: member.ttsVoice,
          creator: member.creator,
          creatorNotes: member.creatorNotes,
          characterVersion: member.characterVersion,
          frontPorchExtensions: member.frontPorchExtensions?.copyWith(),
          rawExtensions: member.rawExtensions == null ? null : Map.of(member.rawExtensions!),
          avatarImages: member.avatarImages,
          primeAvatarIndex: member.primeAvatarIndex,
        )
        ..originLibraryDbId = member.originLibraryDbId
        ..originStableId = member.originStableId
        ..createdAt = member.createdAt;

  Future<CharacterCard?> _card(String groupId, String memberId, {bool forEdit = false}) async {
    final chat = _chat;
    if (chat != null && chat.isGroupMode && chat.activeGroup?.id == groupId) {
      for (final c in chat.groupCharacters) {
        if (c.dbId == memberId) return forEdit ? _stageMember(c) : c;
      }
    }
    for (final row in await _db.getGroupMembers(groupId)) {
      if (row.id == memberId) {
        return GroupMember.fromRow(row).toCharacterCard(resolvedImagePath: '');
      }
    }
    return null;
  }

  bool _open(String groupId) {
    final chat = _chat;
    return chat != null && chat.isGroupMode && chat.activeGroup?.id == groupId;
  }

  GroupChat? _definition(String groupId) {
    if (_open(groupId)) return _chat!.activeGroup;
    return _groups?.getById(groupId);
  }

  Future<Map<String, dynamic>?> detail(String groupId, String memberId) async {
    final c = await _card(groupId, memberId);
    if (c == null) return null;
    final group = await _db.getGroupById(groupId);
    final definition = _definition(groupId);
    final ext = c.frontPorchExtensions;
    final voice = readNarrativeVoice(c);
    return {
      'id': memberId,
      'groupId': groupId,
      'groupName': group?.name ?? '',
      'name': c.name,
      'description': c.description,
      'personality': c.personality,
      'scenario': c.scenario,
      'cardType': c.cardTypeLabel,
      'behaviorInstructions': c.editorRulesFor(CardMode.bot),
      'facilitationRules': c.editorRulesFor(CardMode.scenario),
      'firstMessage': c.firstMessage,
      'mesExample': c.mesExample,
      'systemPrompt': c.systemPrompt,
      'postHistoryInstructions': c.postHistoryInstructions,
      'alternateGreetings': c.alternateGreetings,
      'tags': c.tags,
      'worldNames': c.worldNames,
      'worlds': ?characterWorldsJson(c, _worlds),
      'lorebook': normalizeLorebookJson(c.lorebook == null ? null : jsonEncode(c.lorebook!.toJson())),
      'ttsVoice': c.ttsVoice,
      'zonosAccent': encodeZonosAccent(c.zonosAccent),
      'realism': ext != null ? frontPorchToJson(ext, needsSimWhenSilent: _storage.realismSettings.needsSimDefault) : null,
      'narrativePerspective': voice.perspective,
      'narrativeTense': voice.tense,
      'sex': voice.sex,
      if (definition != null) ...{
        'scene': {
          'timeOfDay': groupSceneOf(definition).timeOfDay,
          'dayCount': groupSceneOf(definition).dayCount,
          'storyStartDate': groupSceneOf(definition).storyStartDate,
          'storyStartTime': groupSceneOf(definition).storyStartTime,
        },
        'others': [
          for (final m in await _db.getGroupMembers(groupId))
            if (m.id != memberId) {'id': m.id, 'name': m.name},
        ],
        'groupValues': () {
          final v = groupMemberValuesOf(definition, memberId);
          return {'systemPrompt': v.systemPrompt, 'note': v.note, 'strength': v.strength, 'noteEnabled': v.noteEnabled, 'feelings': v.feelings};
        }(),
      },
      'lite': c.isLite,
      'realismAllowed': _storage.realismSettings.realismAllowed,
    };
  }

  Future<bool> update(String groupId, String memberId, Map<String, dynamic> fields) async {
    final original = await _card(groupId, memberId, forEdit: true);
    if (original == null) return false;
    final c = fields.containsKey('ttsVoice') || original.ttsVoice?.startsWith('zonos-ref-') == true
        ? detachedCharacterForEditorSave(original) : original;
    final afterglowBefore = c.frontPorchExtensions?.afterglowEnabled ?? true;
    final kitBefore = [...?c.frontPorchExtensions?.traitKit];
    applyCharacterFields(c, fields, needsSimDefault: _storage.realismSettings.needsSimDefault);
    applyCharacterWorlds(c, fields['worlds'], _worlds);
    await _db.transaction(() async {
      await saveGroupMemberCard(_db, c);
      if (fields.containsKey('cardType')) await _refreshPortrait(groupId, memberId, c);
    });
    final chat = _chat;
    if (chat != null && isOpenGroupMember(chat, c)) {
      chat.refreshActiveCharacterCard(c);
      await settleMemberAfterglow(chat, c, afterglowBefore);
    }
    await spreadNewKitEntries(chat, c, kitBefore, groupMemberId: memberId);
    await _saveGroupValues(groupId, memberId, fields['groupValues']);
    return true;
  }

  // The full-size avatar endpoint serves the file directly. Only touch the
  // group's own portrait, never a live card's potentially shared imagePath.
  Future<void> _refreshPortrait(String groupId, String memberId, CharacterCard card) async {
    final roster = GroupRosterEditor(db: _db, groupsDir: _storage.groupsDir);
    final filename = (await roster.rowOf(groupId, memberId))?.avatarFilename;
    if (filename == null || filename.isEmpty || p.basename(filename) != filename || p.basename(groupId) != groupId || groupId == '..') return;
    final file = File(p.join(roster.groupsDir.path, groupId, 'avatars', filename));
    if (!await file.exists()) return;
    final bytes = await V2CardService().memberPortrait(card, file);
    final temporary = await file.parent.createTemp('member_');
    try {
      final next = File(p.join(temporary.path, 'portrait.png'));
      await next.writeAsBytes(bytes, flush: true);
      await next.rename(file.path);
    } finally {
      await temporary.delete(recursive: true);
    }
  }

  Future<void> _saveGroupValues(String groupId, String memberId, Object? json) async {
    final groups = _groups;
    final g = _definition(groupId);
    if (json is! Map || groups == null || g == null) return;
    final now = groupMemberValuesOf(g, memberId);
    final feelings = <String, int>{...now.feelings};
    if (json['feelings'] is Map) {
      for (final e in (json['feelings'] as Map).entries) {
        if (e.value is num) feelings['${e.key}'] = (e.value as num).toInt();
      }
    }
    final next = GroupMemberValues(
      systemPrompt: json['systemPrompt'] is String ? json['systemPrompt'] as String : now.systemPrompt,
      note: json['note'] is String ? json['note'] as String : now.note,
      strength: json['strength'] is num ? (json['strength'] as num).toInt().clamp(1, 10) : now.strength,
      noteEnabled: json['noteEnabled'] is bool ? json['noteEnabled'] as bool : now.noteEnabled,
      feelings: feelings,
    );
    if (next == now) return;
    applyGroupMemberValues(g, memberId, next);
    await groups.save(g);
  }
}
