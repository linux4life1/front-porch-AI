// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card persistence for the character library: insert, full update (PNG +
// row + stable-id re-key + media move), delete of everything a card owns on
// disk, and the per-character memorySources column. The in-memory list and
// change notification stay on the repository.

import 'package:front_porch_ai/services/character_store/character_library_loader.dart';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_media_store.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/utils/utils.dart' show stableGroupIdFrom;

class CharacterCardWriter {
  CharacterCardWriter({required AppDatabase Function() db, required CharacterMediaStore media, required String Function(String stored) resolveImagePath})
    : _db = db,
      _media = media,
      _resolveImagePath = resolveImagePath;

  final AppDatabase Function() _db;
  final CharacterMediaStore _media;
  final String Function(String stored) _resolveImagePath;

  Future<CharacterCard?> activeCardById(String id, List<CharacterCard> knownCards) async {
    final query = _db().select(_db().characters)..where((row) => row.id.equals(id) & row.deletedAt.isNull());
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final card = characterFromRow(row);
    final knownPath = knownCards.where((c) => c.dbId == id).firstOrNull?.imagePath;
    if (knownPath != null && toBasename(knownPath) == card.imagePath) {
      card.imagePath = knownPath;
    } else if (card.imagePath != null) {
      card.imagePath = absoluteImagePath(card.imagePath!);
    }
    try {
      await hydrateCharacterPng(card);
    } catch (error) {
      debugPrint('[CharacterRepository] Failed to load PNG for ${card.name}: $error');
    }
    return card;
  }

  String absoluteImagePath(String imagePath) => p.isAbsolute(imagePath) ? imagePath : _resolveImagePath(imagePath);

  Future<String> insert(CharacterCard character) {
    final dbImagePath = character.imagePath != null ? toBasename(character.imagePath!) : null;
    return _db().insertCharacterReturningId(characterCompanion(character, dbImagePath: dbImagePath));
  }

  Future<void> persistUpdate(CharacterCard card) async {
    final v2Service = V2CardService();

    final fsPath = absoluteImagePath(card.imagePath!);
    card.imagePath = fsPath;

    card.frontPorchExtensions?.ensureStableId();

    await v2Service.saveCardAsPng(card, fsPath, fsPath);

    if (card.dbId == null) return;
    final db = _db();

    String? oldNameForMove;
    String? oldImagePath;
    var inLibrary = false;
    try {
      final existing = await db.getCharacterById(card.dbId!);
      oldNameForMove = existing.name;
      oldImagePath = existing.imagePath;
      inLibrary = true;
    } catch (_) {
      oldNameForMove = null;
    }

    final dbImagePath = card.imagePath != null ? toBasename(card.imagePath!) : null;
    final fromId = stableGroupIdFrom(oldImagePath, oldNameForMove ?? card.name);
    final toId = stableGroupIdFrom(dbImagePath, card.name);
    await db.transaction(() async {
      await db.updateCharacter(characterCompanion(card, dbImagePath: dbImagePath).copyWith(id: Value(card.dbId!), updatedAt: Value(DateTime.now())));
      if (inLibrary && fromId != toId && fromId.isNotEmpty && toId.isNotEmpty) {
        await db.rekeyStableCharacterId(fromId, toId);
      }
    });

    if (oldNameForMove != null) {
      try {
        await _media.moveMediaFolder(oldNameForMove, card.name);
      } catch (e) {
        debugPrint('[CharacterRepository] Avatar folder move skipped: $e');
      }
    }
  }

  Future<void> deleteStored(CharacterCard character, {WorldRepository? worldRepo, Directory? chatsDir}) async {
    if (character.dbId != null) {
      await _db().softDeleteCharacterById(character.dbId!);
    }

    if (character.imagePath != null) {
      try {
        final file = File(character.imagePath!);
        if (await file.exists()) {
          await file.delete();
          print('AG_DEBUG: Deleted character file: ${character.imagePath}');
        }
      } catch (e) {
        print('Error deleting character file: $e');
      }

      if (chatsDir != null) {
        try {
          final charId = p.basenameWithoutExtension(character.imagePath!);
          final chatFolder = Directory('${chatsDir.path}/$charId');
          if (await chatFolder.exists()) {
            await chatFolder.delete(recursive: true);
            print('AG_DEBUG: Deleted chat folder: ${chatFolder.path}');
          }
        } catch (e) {
          print('Error deleting chat folder: $e');
        }
      }
    }

    await _media.deleteMediaFolder(character);

    if (worldRepo != null) {
      final linkedWorld = worldRepo.worlds.where((w) => w.linkedCharacterName == character.name).toList();
      for (final world in linkedWorld) {
        await worldRepo.deleteWorld(world);
      }
    }
  }

  Future<List<String>> memorySources(String characterDbId) async {
    try {
      final dbChar = await _db().getCharacterById(characterDbId);
      final ms = dbChar.memorySources;
      if (ms.isEmpty || ms == '[]') return [];
      return List<String>.from((jsonDecode(ms) as List).map((e) => e.toString()));
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to get memorySources: $e');
      return [];
    }
  }

  Future<void> setMemorySources(String characterDbId, List<String> sources) async {
    try {
      await _db().updateCharacter(CharactersCompanion(id: Value(characterDbId), memorySources: Value(jsonEncode(sources))));
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to set memorySources: $e');
      rethrow;
    }
  }
}
