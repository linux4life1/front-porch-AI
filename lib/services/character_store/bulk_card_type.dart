// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../database/database.dart';
import '../../models/models.dart';
import '../character_repository.dart';
import '../chat_service.dart';
import '../group_member_card_save.dart';
import '../storage_service.dart';
import 'character_editor_write.dart';
import 'character_image_path.dart';
import 'character_store.dart';

/// Freeze the roster at confirmation. A later addition to a selected group
/// must not be converted, even when a batch runs for several minutes.
typedef CardTarget = ({String id, String? groupId});

enum TypeChange { changed, unchanged, unsupported, failed }

typedef TypeChangeResult = ({String name, TypeChange status});

class BulkCardType {
  BulkCardType(this._db, this._storage, this._repo, this._chat);

  final AppDatabase _db;
  final StorageService _storage;
  final CharacterRepository _repo;
  final ChatService? _chat;

  Future<List<TypeChangeResult>> apply(Iterable<CardTarget> targets, CardMode type, {void Function(int)? onProgress}) async {
    if (type == CardMode.unsupported) throw ArgumentError.value(type);
    final results = <TypeChangeResult>[];
    var refresh = false;
    await _repo.whenLoaded;
    late final saveType = _repo.cardTypeWriter();
    for (final target in targets.toSet()) {
      final group = target.groupId;
      final id = target.id;
      var name = id;
      try {
        final status = await serializeCharacterEditorWrite(
          group == null ? 'character:$id' : 'member:$id',
          () => group == null ? _library(id, type, saveType, (label) => name = label) : _member(group, id, type, (label) => name = label),
        );
        if (group == null && status == TypeChange.changed) refresh = true;
        results.add((name: name, status: status));
      } catch (error) {
        debugPrint('[Card type] Could not change $id: $error');
        results.add((name: name, status: TypeChange.failed));
      }
      onProgress?.call(results.length);
    }
    if (refresh) _repo.notifyCharactersChanged();
    return results;
  }

  TypeChange _convert(CharacterCard card, CardMode type) {
    if (card.hasUnsupportedCardMode) return TypeChange.unsupported;
    if (card.cardMode == type) return TypeChange.unchanged;
    // Do not silently throw away a newer editor's fields on the active type.
    final block = card.rawExtensions?[cardModeExtension];
    if (block is Map && block.keys.any((key) => key != 'kind' && key != 'version' && key != card.cardMode.rulesKey)) {
      return TypeChange.unsupported;
    }
    try {
      card.saveCardType(type, behavior: card.editorRulesFor(CardMode.bot), facilitation: card.editorRulesFor(CardMode.scenario), keepInactiveRules: true);
      return TypeChange.changed;
    } on FormatException {
      return TypeChange.unsupported;
    }
  }

  Future<TypeChange> _library(String id, CardMode type, Future<void> Function(CharacterCard, CharacterCard) save, void Function(String) identify) async {
    final row = await (_db.select(_db.characters)..where((c) => c.id.equals(id) & c.deletedAt.isNull())).getSingleOrNull();
    if (row == null) return TypeChange.failed;
    identify(row.name);
    final path = row.imagePath;
    if (path == null || path.isEmpty) return TypeChange.failed;
    final original = characterFromRow(row)..imagePath = resolveStoredCharacterImage(_storage.charactersDir.path, path);
    // Unlike opening the editor, a migration must never substitute a blank
    // portrait or assume a missing extension means Character after a bad read.
    if (!await hydrateCharacterPng(original)) return TypeChange.failed;
    if (original.cardMode == type) return TypeChange.unchanged;
    final draft = detachedCharacterForEditorSave(original);
    final status = _convert(draft, type);
    if (status != TypeChange.changed) return status;
    await save(draft, original);
    return status;
  }

  Future<TypeChange> _member(String groupId, String id, CardMode type, void Function(String) identify) async {
    final chat = _chat;
    final active = chat?.activeGroup?.id == groupId ? chat?.groupCharacters.where((c) => c.dbId == id).firstOrNull : null;
    final saved = await _db.transaction(() async {
      final group = await _db.getGroupById(groupId);
      if (group == null || group.deletedAt != null) return (TypeChange.failed, null);
      final row = await (_db.select(_db.groupMembers)..where((m) => m.id.equals(id) & m.groupId.equals(groupId))).getSingleOrNull();
      if (row == null) return (TypeChange.failed, null);
      identify('${group.name} / ${row.name}');
      final member = GroupMember.fromRow(row);
      if (member.rawExtensions == null && !const [null, '', '{}'].contains(row.rawExtensions)) return (TypeChange.unsupported, null);
      final card = member.toCharacterCard(resolvedImagePath: active?.imagePath ?? '');
      final status = _convert(card, type);
      if (status != TypeChange.changed) return (status, null);
      // Only the private copy's type and instructions change. In particular
      // never round-trip the group's live state or its library origin.
      await _db.updateGroupMember(GroupMembersCompanion(id: Value(id), rawExtensions: Value(jsonEncode(card.rawExtensions)), updatedAt: Value(DateTime.now())));
      await refreshGroupMemberPortrait(_storage.groupsDir, row, card, cardTypeOnly: true);
      return (status, card);
    });
    if (saved.$2 case final card?) {
      if (chat != null && chat.activeGroup?.id == groupId && isOpenGroupMember(chat, card)) chat.refreshActiveCharacterCard(card);
    }
    return saved.$1;
  }
}
