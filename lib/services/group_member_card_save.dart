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

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter/foundation.dart' show debugPrint;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat_service.dart';

import 'character_store/character_editor_write.dart';
import 'v2_card_service.dart';

bool isOpenGroupMember(ChatService chat, CharacterCard card) =>
    chat.isGroupMode && chat.groupCharacters.any((c) => identical(c, card) || (c.dbId != null && c.dbId == card.dbId));

GroupMembersCompanion groupMemberCardColumns(CharacterCard card) {
  final ext = card.frontPorchExtensions;
  final raw = card.rawExtensions;
  return GroupMembersCompanion(
    id: Value(card.dbId!),
    name: Value(card.name),
    description: Value(card.description),
    personality: Value(card.personality),
    scenario: Value(card.scenario),
    firstMessage: Value(card.firstMessage),
    mesExample: Value(card.mesExample),
    systemPrompt: Value(card.systemPrompt),
    postHistoryInstructions: Value(card.postHistoryInstructions),
    alternateGreetings: Value(jsonEncode(card.alternateGreetings)),
    tags: Value(jsonEncode(card.tags)),
    ttsVoice: Value(card.ttsVoice),
    lorebook: Value(card.lorebook != null ? jsonEncode(card.lorebook!.toJson()) : null),
    worldNames: Value(jsonEncode(card.allWorldNames)),
    frontPorchExtensions: ext == null ? const Value.absent() : Value(jsonEncode(ext.toJson())),
    rawExtensions: raw == null ? const Value.absent() : Value(jsonEncode(raw)),
    updatedAt: Value(DateTime.now()),
  );
}

Future<void> saveGroupMemberExtensions(AppDatabase db, CharacterCard card) {
  final id = card.dbId;
  final ext = card.frontPorchExtensions;
  if (id == null || id.isEmpty || ext == null) {
    throw ArgumentError.value(card.name, 'card', 'a group member\'s extensions are saved by its row id');
  }
  return db.updateGroupMember(GroupMembersCompanion(id: Value(id), frontPorchExtensions: Value(jsonEncode(ext.toJson())), updatedAt: Value(DateTime.now())));
}

bool liveMemberAfterglow(ChatService chat, CharacterCard card, bool opened) {
  if (!chat.isGroupMode) return opened;
  CharacterCard? live;
  for (final c in chat.groupCharacters) {
    if (c.dbId != null && c.dbId == card.dbId) live = c;
  }
  if (live == null || identical(live, card)) return opened;
  final now = live.frontPorchExtensions?.afterglowEnabled ?? true;
  final ext = card.frontPorchExtensions;
  if (ext == null) {
    card.frontPorchExtensions = live.frontPorchExtensions?.copyWith();
  } else if (ext.afterglowEnabled == opened) {
    card.frontPorchExtensions = ext.copyWith(afterglowEnabled: now);
  }
  return now;
}

Future<void> settleMemberAfterglow(ChatService chat, CharacterCard saved, bool before) async {
  if (!isOpenGroupMember(chat, saved)) return;
  final edited = saved.frontPorchExtensions?.afterglowEnabled ?? true;
  if (edited == before) return;
  saved.frontPorchExtensions = (saved.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(afterglowEnabled: before);
  await chat.setMemberAfterglowEnabled(saved, edited);
}

Future<bool> groupMemberExtensionsUnreadable(AppDatabase db, String id) async {
  final row = await db.customSelect('SELECT front_porch_extensions AS e FROM group_members WHERE id = ?', variables: [Variable(id)]).getSingleOrNull();
  final raw = row?.data['e'] as String?;
  if (raw == null || raw.trim().isEmpty) return false;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return true;
    if (decoded.isEmpty) return false;
    FrontPorchExtensions.fromJson(Map<String, dynamic>.from(decoded));
    return false;
  } catch (_) {
    return true;
  }
}

Future<void> saveGroupMemberCard(AppDatabase db, CharacterCard card, {bool preserveVoice = false, Map<String, dynamic>? expected}) async {
  final id = card.dbId;
  if (id == null || id.isEmpty) {
    throw ArgumentError.value(card.name, 'card', 'a group member is saved by its row id, and this card has none');
  }
  if (card.frontPorchExtensions != null && await groupMemberExtensionsUnreadable(db, id)) {
    debugPrint(
      '[GroupMember] $id keeps the extensions it could not read; this '
      "save's Realism settings were not written",
    );
    card.frontPorchExtensions = null;
  }
  final save = CharacterVoiceSave.current;
  final columns = groupMemberCardColumns(card);
  await db.transaction(() async {
    await db.checkCharacterVoiceActivation('member:$id', save?.operation, lockWriter: true);
    final member = await (db.select(db.groupMembers)..where((row) => row.id.equals(id))).getSingleOrNull();
    if (member == null) throw StateError('The group member being edited does not exist.');
    if (expected != null && !sameCardValue(expected, GroupMember.fromRow(member).toCharacterCard(resolvedImagePath: '').toJson())) {
      throw StateError('This group member changed during Save. Review the changes and try again.');
    }
    if (save == null) {
      await db.updateGroupMember(preserveVoice ? columns.copyWith(ttsVoice: const Value.absent()) : columns);
      return;
    }
    save.verifyPreviousVoice(member.ttsVoice);
    await db.updateGroupMember(columns);
    await save.record(db, id: id, name: card.name, assignedVoice: card.ttsVoice);
  });
}

// The full-size avatar endpoint serves the file directly. Only touch the
// group's own portrait, never a live card's potentially shared imagePath.
Future<void> refreshGroupMemberPortrait(Directory groupsDir, GroupMemberRow row, CharacterCard card, {bool cardTypeOnly = false}) async {
  final filename = row.avatarFilename;
  final groupId = row.groupId;
  if (filename == null || filename.isEmpty || p.basename(filename) != filename || p.basename(groupId) != groupId || groupId == '..') return;
  final file = File(p.join(groupsDir.path, groupId, 'avatars', filename));
  if (!await file.exists()) return;
  final service = V2CardService();
  final bytes = cardTypeOnly ? service.patchCardType(card, await file.readAsBytes(), allowPlainPortrait: true) : await service.memberPortrait(card, file);
  await replaceCardFile(file, bytes);
}
