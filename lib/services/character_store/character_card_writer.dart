// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card persistence for the character library: insert, full update (PNG +
// row + stable-id re-key + media move), delete of everything a card owns on
// disk, and the per-character memorySources column. The in-memory list and
// change notification stay on the repository.

import 'package:front_porch_ai/models/zonos_accent.dart';

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/character_image_revision_receipts.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_media_store.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/character_store/character_image_path.dart';
import 'package:front_porch_ai/services/character_store/character_image_revisions.dart' show CharacterImageRevisions;
import 'package:front_porch_ai/services/character_store/character_library_loader.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart' show portraitWriteTarget;
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/utils/utils.dart' show stableGroupIdFrom;

class CharacterCardWriter {
  CharacterCardWriter({required this._db, required this._media, required this._storage, required this._resolveImagePath});

  final AppDatabase Function() _db;
  final CharacterMediaStore _media;
  final StorageService _storage;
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

  Future<void> saveNew(CharacterCard card, String? portraitPath, {Uint8List? portraitBytes}) async {
    final bytes = await V2CardService().encodeCharacterCardToPngBytes(card, portraitPath, portraitBytes: portraitBytes);
    final save = CharacterVoiceSave.current;
    if (save == null) {
      await File(card.imagePath!).writeAsBytes(bytes);
      card.dbId = await insert(card);
      return;
    }
    final db = _db();
    final id = await _publishRevision(db, card, bytes, (path) async {
      final row = characterCompanion(card, dbImagePath: storedCharacterImagePath(path));
      final id = await db.insertCharacterReturningId(row);
      await save.record(db, id: id, name: card.name, assignedVoice: card.ttsVoice);
      return id;
    });
    card.dbId = id;
  }

  CharacterImageRevisions _revisions(AppDatabase db) => CharacterImageRevisions(
    Directory(p.join(_storage.charactersDir.path, characterVoiceRevisionDirectory)),
    db: db,
    onCleanupError: (error) => debugPrint('[CharacterRepository] Card revision cleanup deferred: $error'),
  );

  Future<void> recoverRevisions() => _revisions(_db()).recover();

  Future<T> _publishRevision<T>(AppDatabase db, CharacterCard card, List<int> bytes, Future<T> Function(String path) publish) async {
    return _revisions(db).publish(toBasename(card.imagePath!), bytes, (path, revision) async {
      final result = await db.transaction(() async {
        final result = await publish(path);
        // The receipt records that this PNG was ever visible. The current
        // row can already point to a later revision when a restart repairs it.
        await db.recordCharacterImageRevision(revision);
        return result;
      });
      card.imagePath = path;
      return result;
    });
  }

  Future<String> updatePortrait(CharacterCard current, String sourcePath) async {
    final db = _db();
    final expected = current.imagePath;
    final expectedStored = expected == null ? null : storedCharacterImagePath(expected);
    final id = current.dbId!;
    Future<void> publish(String path) async {
      await db.checkCharacterVoiceActivation('character:$id', CharacterVoiceSave.current?.operation, lockWriter: true);
      final row = await db.getCharacterById(id);
      if (row.deletedAt != null || row.imagePath != expectedStored) {
        throw StateError('The character changed while saving the portrait. Reopen the editor before saving.');
      }
      await db.updateCharacterImagePath(id, storedCharacterImagePath(path));
    }

    if (expectedStored?.startsWith('$characterVoiceRevisionDirectory/') == true && expected != sourcePath) {
      // Keep the latest card metadata and apply only the replacement pixels.
      final bytes = await V2CardService().encodeCharacterCardToPngBytes(current, sourcePath);
      await _publishRevision(db, current, bytes, publish);
      return current.imagePath!;
    }
    await db.transaction(() => publish(sourcePath));
    return sourcePath;
  }

  // A library can contain a row with a missing optional portrait. Preserve
  // the normal default-avatar fallback, but never hide other read failures.
  Future<Uint8List?> _readPortrait(File file) async {
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  Future<void> persistUpdate(
    CharacterCard card, {
    String? expectedImagePath,
    Uint8List? portraitBytes,
    ({String? path})? importPortrait,
    bool retainPortraitMetadata = false,
    bool cardTypeOnly = false,
    CharacterCard? expectedCard,
    ReviewVoiceEdit? voiceEdit,
  }) async {
    final db = _db();
    final id = card.dbId;
    final existing = id == null ? null : await (db.select(db.characters)..where((row) => row.id.equals(id))).getSingleOrNull();
    final save = CharacterVoiceSave.current;
    if (existing?.deletedAt != null || (save != null && existing == null)) throw StateError('The character being edited does not exist.');
    if (expectedImagePath != null && existing?.imagePath != storedCharacterImagePath(expectedImagePath)) {
      throw StateError('The saved revision changed. Try saving the description again.');
    }
    if (voiceEdit != null && existing != null) {
      final saved = characterFromRow(existing);
      if (saved.imagePath != null) {
        saved.imagePath = absoluteImagePath(saved.imagePath!);
        if (await File(saved.imagePath!).exists()) await hydrateCharacterPng(saved);
      }
      expectedCard = saved;
      if (voiceEdit.original case final original?) mergeConcurrentCardEdits(original, card, saved);
      final edit = voiceEdit.accentEdit;
      if (edit == null) {
        if (card.zonosAccent != saved.zonosAccent) card.zonosAccent = saved.zonosAccent;
      } else if (edit.baseline != saved.zonosAccent && card.zonosAccent != saved.zonosAccent) {
        throw StateError('The saved accent changed. Check the current accent before applying your choice again.');
      }
      if (save == null && voiceEdit.useCurrent) {
        card.ttsVoice = existing.ttsVoice;
      } else if (save == null && (voiceEdit.baseline ?? '') != (existing.ttsVoice ?? '')) {
        throw StateError('The saved voice changed. Reopen the editor before saving.');
      }
    }

    var fsPath = card.imagePath == null ? portraitWriteTarget(card: card, storage: _storage).path : absoluteImagePath(card.imagePath!);
    final previousPath = existing?.imagePath;
    // Keep an explicit voice selection while following the latest portrait,
    // even if another editor changed the filename.
    final keepPortrait = (expectedCard != null || save != null) && portraitBytes == null && importPortrait == null && previousPath != null;
    if (keepPortrait) {
      fsPath = absoluteImagePath(previousPath);
    } else if (previousPath != null &&
        previousPath.startsWith('$characterVoiceRevisionDirectory/') &&
        toBasename(previousPath) == toBasename(fsPath) &&
        previousPath != storedCharacterImagePath(fsPath)) {
      fsPath = absoluteImagePath(previousPath);
      if (save == null && expectedCard == null) card.ttsVoice = existing!.ttsVoice;
    }
    card.imagePath = fsPath;

    if (!cardTypeOnly) card.frontPorchExtensions?.ensureStableId();

    final staged = save != null || (id != null && previousPath?.startsWith('$characterVoiceRevisionDirectory/') == true);
    // Published revisions are immutable. Legacy portraits can be overwritten
    // in place, so encode the exact bytes we will compare under the write lock.
    final legacySource = keepPortrait && !previousPath.startsWith('$characterVoiceRevisionDirectory/') ? File(fsPath) : null;
    final snapshot = legacySource == null ? null : await _readPortrait(legacySource);
    final fromId = stableGroupIdFrom(previousPath, existing?.name ?? card.name);
    Future<void> publish(String path, {List<int>? writePng}) async {
      if (id == null) return;
      await db.checkCharacterVoiceActivation('character:$id', save?.operation, lockWriter: true);
      final current = await (db.select(db.characters)..where((row) => row.id.equals(id) & row.deletedAt.isNull())).getSingleOrNull();
      if (current == null) {
        if (existing != null || staged) throw StateError('The character being edited does not exist.');
        if (writePng != null) await File(path).writeAsBytes(writePng);
        return;
      }
      // Even a portrait-only update rewrites the voice in both the PNG and
      // the row. Never publish it over a competing commit made during encoding.
      if (current != existing) {
        throw StateError('The character changed while saving. Reopen the editor before saving.');
      }
      if (legacySource != null && !listEquals(snapshot, await _readPortrait(legacySource))) {
        throw StateError('The portrait changed during Save. Save again to keep the latest portrait.');
      }
      // Legacy PNGs can change without changing path or even timestamp.
      // A cooperating writer now holds SQLite's write lock. Check the exact
      // saved inputs used to prepare this edit before publishing any bytes.
      if (expectedCard case final expected?) {
        final latest = characterFromRow(current);
        if (latest.imagePath case final path?) {
          latest.imagePath = absoluteImagePath(path);
          try {
            await hydrateCharacterPng(latest);
          } on PathNotFoundException {
            // A missing optional image can be recreated with new pixels or
            // the default avatar. Still compare all row-backed fields below.
            final missingLegacyPortrait = legacySource != null && snapshot == null;
            if (portraitBytes == null && !missingLegacyPortrait) rethrow;
          }
        }
        if (!sameCardValue(latest.toJson(), expected.toJson())) {
          throw StateError('This character changed during Save. Review the changes and try again.');
        }
      }
      save?.verifyPreviousVoice(current.ttsVoice);
      final dbImagePath = storedCharacterImagePath(path);
      if (cardTypeOnly) {
        // Type lives in the PNG. Leave all other row fields as they were.
        await db.updateCharacter(CharactersCompanion(id: Value(id), imagePath: Value(dbImagePath), updatedAt: Value(DateTime.now())));
        if (writePng != null) await replaceCardFile(File(path), writePng);
        return;
      }
      if (writePng != null) await File(path).writeAsBytes(writePng);
      final updated = await db.updateCharacter(characterCompanion(card, dbImagePath: dbImagePath).copyWith(id: Value(id), updatedAt: Value(DateTime.now())));
      if (save != null && !updated) throw StateError('The character being edited does not exist.');
      final toId = stableGroupIdFrom(dbImagePath, card.name);
      if (existing != null && fromId != toId && fromId.isNotEmpty && toId.isNotEmpty) {
        await db.rekeyStableCharacterId(fromId, toId);
      }
      if (save != null) await save.record(db, id: id, name: card.name, assignedVoice: card.ttsVoice);
    }

    final sourcePath = importPortrait == null ? fsPath : importPortrait.path;
    final bytes = cardTypeOnly
        ? V2CardService().patchCardType(card, snapshot ?? await File(fsPath).readAsBytes())
        : await V2CardService().encodeCharacterCardToPngBytes(
            card,
            legacySource == null ? sourcePath : null,
            portraitBytes: snapshot ?? portraitBytes,
            retainMetadata: retainPortraitMetadata,
          );
    if (staged) {
      await _publishRevision(db, card, bytes, publish);
      if (id != null && legacySource != null && snapshot != null) {
        await _revisions(db).rememberLegacy(id, legacySource, toBasename(fsPath), snapshot);
      }
    } else if (id == null) {
      await File(fsPath).writeAsBytes(bytes);
      return;
    } else {
      await db.transaction(() => publish(fsPath, writePng: bytes));
    }

    if (cardTypeOnly) return;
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
    if (character.dbId case final id?) {
      final db = _db();
      await db.transaction(() async {
        await db.checkCharacterVoiceActivation('character:$id', CharacterVoiceSave.current?.operation, lockWriter: true);
        await db.softDeleteCharacterById(id);
      });
    }

    if (character.imagePath != null) {
      try {
        final file = File(character.imagePath!);
        if (storedCharacterImagePath(file.path).startsWith('$characterVoiceRevisionDirectory/')) {
          await _revisions(_db()).pruneDeleted(toBasename(file.path), character.dbId);
        } else if (await file.exists()) {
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
