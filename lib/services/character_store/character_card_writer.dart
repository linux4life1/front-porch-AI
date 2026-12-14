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
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_media_store.dart';
import 'package:front_porch_ai/services/character_store/character_image_path.dart';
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
    if (knownPath != null && storedCharacterImagePath(knownPath) == card.imagePath) {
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

  Future<String> insert(CharacterCard character) async {
    final db = _db();
    final dbImagePath = character.imagePath != null ? storedCharacterImagePath(character.imagePath!) : null;
    final row = characterCompanion(character, dbImagePath: dbImagePath);
    final save = CharacterVoiceSave.current;
    if (save == null) return db.insertCharacterReturningId(row);
    return db.transaction(() async {
      final id = await db.insertCharacterReturningId(row);
      await save.record(db, id: id, name: character.name, assignedVoice: character.ttsVoice);
      return id;
    });
  }

  Future<String> stageCardRevision(CharacterCard card, String? sourcePath) async {
    final relative = p.posix.join(characterVoiceRevisionDirectory, const Uuid().v4(), toBasename(card.imagePath!));
    final output = File(_resolveImagePath(relative));
    await output.parent.create(recursive: true);
    final bytes = await V2CardService().encodeCharacterCardToPngBytes(card, sourcePath);
    await output.writeAsBytes(bytes, flush: true);
    return output.path;
  }

  Future<void> discardUncommittedRevision(String path) async {
    final db = _db();
    final stored = storedCharacterImagePath(path);
    if (!stored.startsWith('$characterVoiceRevisionDirectory/')) return;
    try {
      final row = await (db.select(db.characters)..where((row) => row.imagePath.equals(stored))..limit(1)).getSingleOrNull();
      if (row == null) await File(_resolveImagePath(stored)).parent.delete(recursive: true);
    } catch (error) {
      debugPrint('[CharacterRepository] Uncommitted card revision cleanup deferred: $error');
    }
  }

  Future<void> persistUpdate(CharacterCard card, {String? expectedImagePath}) async {
    final v2Service = V2CardService();

    final db = _db();
    final id = card.dbId;
    final existing = id == null ? null : await (db.select(db.characters)..where((row) => row.id.equals(id))).getSingleOrNull();
    final save = CharacterVoiceSave.current;
    if (existing?.deletedAt != null || (save != null && existing == null)) throw StateError('The character being edited does not exist.');
    if (expectedImagePath != null && existing?.imagePath != storedCharacterImagePath(expectedImagePath)) {
      throw StateError('The saved revision changed. Try saving the description again.');
    }

    var fsPath = absoluteImagePath(card.imagePath!);
    final previousPath = existing?.imagePath;
    if (previousPath != null &&
        previousPath.startsWith('$characterVoiceRevisionDirectory/') &&
        toBasename(previousPath) == toBasename(fsPath) &&
        previousPath != storedCharacterImagePath(fsPath)) {
      fsPath = absoluteImagePath(previousPath);
      if (save == null) card.ttsVoice = existing!.ttsVoice;
    }
    card.imagePath = fsPath;

    card.frontPorchExtensions?.ensureStableId();

    final staged = save != null || (id != null && previousPath?.startsWith('$characterVoiceRevisionDirectory/') == true);
    if (staged) {
      card.imagePath = await stageCardRevision(card, fsPath);
    } else {
      await v2Service.saveCardAsPng(card, fsPath, fsPath);
    }

    if (id == null) return;

    final dbImagePath = storedCharacterImagePath(card.imagePath!);
    final fromId = stableGroupIdFrom(previousPath, existing?.name ?? card.name);
    final toId = stableGroupIdFrom(dbImagePath, card.name);
    try {
      await db.transaction(() async {
        final current = await (db.select(db.characters)..where((row) => row.id.equals(id) & row.deletedAt.isNull())).getSingleOrNull();
        if (current == null) {
          if (existing != null || staged) throw StateError('The character being edited does not exist.');
          return;
        }
        if ((staged || current.imagePath?.startsWith('$characterVoiceRevisionDirectory/') == true) && current != existing) {
          throw StateError('The character changed while saving. Reopen the editor before saving.');
        }
        save?.verifyPreviousVoice(current.ttsVoice);
        final updated = await db.updateCharacter(characterCompanion(card, dbImagePath: dbImagePath).copyWith(id: Value(id), updatedAt: Value(DateTime.now())));
        if (save != null && !updated) throw StateError('The character being edited does not exist.');
        if (existing != null && fromId != toId && fromId.isNotEmpty && toId.isNotEmpty) {
          await db.rekeyStableCharacterId(fromId, toId);
        }
        if (save != null) await save.record(db, id: id, name: card.name, assignedVoice: card.ttsVoice);
      });
    } catch (_) {
      if (staged) {
        await discardUncommittedRevision(card.imagePath!);
        card.imagePath = fsPath;
      }
      rethrow;
    }

    final oldNameForMove = existing?.name;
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
