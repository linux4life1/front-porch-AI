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

  Future<CharacterCard?> _card(String groupId, String memberId) async {
    final chat = _chat;
    final image = chat != null && chat.isGroupMode && chat.activeGroup?.id == groupId
        ? chat.groupCharacters.where((card) => card.dbId == memberId).firstOrNull?.imagePath
        : null;
    for (final row in await _db.getGroupMembers(groupId)) {
      if (row.id == memberId) {
        return GroupMember.fromRow(row).toCharacterCard(resolvedImagePath: image ?? '');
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
    return _detailFor(groupId, memberId, c);
  }

  Future<Map<String, dynamic>> _detailFor(String groupId, String memberId, CharacterCard c) async {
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
      'voiceCast': c.voiceCast.toJson(),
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

  Future<bool> update(String groupId, String memberId, Map<String, dynamic> fields, {Future<void> Function(Map<String, dynamic>)? verify}) async {
    final c = await _card(groupId, memberId);
    if (c == null) return false;
    final before = c.toJson();
    if (verify != null) await verify(await _detailFor(groupId, memberId, c));
    final afterglowBefore = c.frontPorchExtensions?.afterglowEnabled ?? true;
    final kitBefore = [...?c.frontPorchExtensions?.traitKit];
    applyCharacterFields(c, fields, needsSimDefault: _storage.realismSettings.needsSimDefault);
    applyCharacterWorlds(c, fields['worlds'], _worlds);
    final preserveVoice = !fields.containsKey('ttsVoice');
    final publishValues = await _db.transaction(() async {
      await saveGroupMemberCard(_db, c, preserveVoice: preserveVoice, expected: before);
      final publish = await _saveGroupValues(groupId, memberId, fields['groupValues']);
      if (fields.containsKey('cardType') || fields.containsKey('voiceCast')) await _refreshPortrait(groupId, memberId, c);
      return publish;
    });
    publishValues?.call();
    final chat = _chat;
    if (chat != null && isOpenGroupMember(chat, c)) {
      if (preserveVoice) {
        final stored = (await _db.getGroupMembers(groupId)).where((row) => row.id == memberId).firstOrNull;
        if (stored == null) return false;
        c.ttsVoice = stored.ttsVoice;
      }
      chat.refreshActiveCharacterCard(c);
      await settleMemberAfterglow(chat, c, afterglowBefore);
    }
    await spreadNewKitEntries(chat, c, kitBefore, groupMemberId: memberId);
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

  Future<void Function()?> _saveGroupValues(String groupId, String memberId, Object? json) async {
    final groups = _groups;
    final g = _definition(groupId);
    if (json is! Map || json.isEmpty) return null;
    if (groups == null || g == null) throw StateError('This group is no longer available.');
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
    if (next == now) return null;
    return groups.stageMemberValues(g, memberId, next);
  }
}
