// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Avatar-gallery media for the character library: expression and look rows,
// their files under Characters/<safeName>/{avatars,looks}/, and the
// media-folder move a rename needs.

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class CharacterMediaStore {
  CharacterMediaStore({
    required AppDatabase Function() db,
    required StorageService storage,
    required List<CharacterCard> Function() characters,
    required Future<CharacterCard?> Function(String id) cardById,
    required Future<void> Function(CharacterCard card, Uint8List pixels) savePortraitSilently,
  }) : _db = db,
       _storage = storage,
       _characters = characters,
       _cardById = cardById,
       _savePortraitSilently = savePortraitSilently;

  final AppDatabase Function() _db;
  final StorageService _storage;
  final List<CharacterCard> Function() _characters;
  final Future<CharacterCard?> Function(String id) _cardById;

  final Future<void> Function(CharacterCard card, Uint8List pixels) _savePortraitSilently;

  Directory _mediaDir(String characterName, String sub) => Directory(p.join(_storage.charactersDir.path, mediaFolderName(characterName), sub));

  Future<List<AvatarImage>> avatarImages(String characterId) async {
    try {
      final driftAvatars = await _db().getAvatarImagesByCharacterId(characterId);
      return driftAvatars.map(avatarFromRow).toList();
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to get avatar images: $e');
      return [];
    }
  }

  Future<T> _mutate<T>(String characterId, Future<T> Function() write) {
    final db = _db();
    return db.transaction(() async {
      await db.checkCharacterVoiceActivation('character:$characterId', CharacterVoiceSave.current?.operation, lockWriter: true);
      return write();
    });
  }

  Future<String> addAvatar(String characterId, String characterName, Uint8List imageBytes, String? label, {String? mediaId}) =>
      _mutate(characterId, () => _writeAvatar(characterId, characterName, imageBytes, label, mediaId));

  Future<void> addExpressionAvatars(String characterId, String characterName, Iterable<({Uint8List bytes, String label})> entries) async {
    final written = <File>[];
    try {
      await _mutate(characterId, () async {
        for (final entry in entries) {
          await _writeAvatar(characterId, characterName, entry.bytes, entry.label, null, batchFiles: written);
        }
      });
    } catch (_) {
      for (final file in written) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException catch (error) {
          debugPrint('[CharacterRepository] Could not remove a failed expression upload: $error');
        }
      }
      rethrow;
    }
  }

  Future<String> _writeAvatar(String characterId, String characterName, Uint8List imageBytes, String? label, String? mediaId, {List<File>? batchFiles}) async {
    try {
      if (mediaId != null && await _db().getAvatarById(mediaId) != null) {
        return mediaId;
      }
      debugPrint('[CharacterRepository] addAvatar: started, characterId=$characterId, label=$label');
      final avatarDir = _mediaDir(characterName, 'avatars');
      if (!await avatarDir.exists()) {
        await avatarDir.create(recursive: true);
      }
      final suffix = batchFiles != null ? const Uuid().v4() : DateTime.now().millisecondsSinceEpoch.toString();
      final filename = 'avatar_$suffix.png';
      final filePath = p.join(avatarDir.path, filename);
      debugPrint('[CharacterRepository] addAvatar: writing file=$filePath');
      final file = File(filePath);
      batchFiles?.add(file);
      await file.writeAsBytes(imageBytes);
      debugPrint('[CharacterRepository] addAvatar: file written');

      final displayOrder = await _db().countAvatarsForCharacter(characterId);
      final avatarId = mediaId ?? const Uuid().v4();
      debugPrint('[CharacterRepository] addAvatar: inserting DB record, filename=$filename, displayOrder=$displayOrder');
      await _db().insertAvatar(
        AvatarImagesCompanion(
          id: Value(avatarId),
          characterId: Value(characterId),
          filename: Value(filename),
          label: Value(label),
          displayOrder: Value(displayOrder),
        ),
      );
      debugPrint('[CharacterRepository] addAvatar: DB insert done');
      return avatarId;
    } catch (e) {
      debugPrint('[CharacterRepository] addAvatar: ERROR: $e');
      rethrow;
    }
  }

  Future<String> addLook(String characterId, String characterName, Uint8List imageBytes, {bool bootstrapMissingPortrait = true, String? mediaId}) async {
    final card = await _cardById(characterId);
    if (card != null && bootstrapMissingPortrait) {
      final needsPortrait = !hasUsablePortrait(card, _storage) || await isPlaceholderPortrait(card, _storage);
      if (needsPortrait) {
        final wrote = await bootstrapPortraitIfMissing(card: card, storage: _storage, bytes: imageBytes, savePortrait: _savePortraitSilently);
        if (wrote) return '';
      }
    }
    return _mutate(characterId, () => _writeLook(characterId, characterName, imageBytes, mediaId: mediaId));
  }

  Future<String> _writeLook(String characterId, String characterName, Uint8List imageBytes, {String? mediaId}) async {
    if (mediaId != null && await _db().getAvatarById(mediaId) != null) {
      return mediaId;
    }
    final looksDir = _mediaDir(characterName, 'looks');
    if (!await looksDir.exists()) {
      await looksDir.create(recursive: true);
    }
    final filename = 'look_${mediaId ?? DateTime.now().millisecondsSinceEpoch}.png';
    await File(p.join(looksDir.path, filename)).writeAsBytes(imageBytes);

    final displayOrder = await _db().countAvatarsForCharacter(characterId);
    final avatarId = mediaId ?? const Uuid().v4();
    await _db().insertAvatar(
      AvatarImagesCompanion(
        id: Value(avatarId),
        characterId: Value(characterId),
        filename: Value(filename),
        label: Value(AvatarImage.lookLabel),
        displayOrder: Value(displayOrder),
      ),
    );
    return avatarId;
  }

  Future<void> removeAvatar(String characterId, String avatarId) => _mutate(characterId, () => _removeAvatar(characterId, avatarId));

  Future<void> _removeAvatar(String characterId, String avatarId) async {
    try {
      final avatar = await _db().getAvatarById(avatarId);
      if (avatar != null) {
        final char = _characters().where((c) => c.dbId == characterId).firstOrNull;
        if (char != null && char.name.isNotEmpty) {
          final model = avatarFromRow(avatar);
          final file = File(p.join(_mediaDir(char.name, model.subfolder).path, avatar.filename));
          if (await file.exists()) {
            await file.delete();
          }
        }
      }
      await _db().deleteAvatar(avatarId);
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to remove avatar: $e');
      rethrow;
    }
  }

  Future<void> setPrimeAvatar(String characterId, int primeIndex) async {
    try {
      await _mutate(characterId, () => _db().updatePrimeAvatarIndex(characterId, primeIndex));
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to set prime avatar: $e');
      rethrow;
    }
  }

  Future<void> updateAvatarLabel(String avatarId, String label) async {
    try {
      final avatar = await _db().getAvatarById(avatarId);
      if (avatar != null) await _mutate(avatar.characterId, () => _db().updateAvatarLabel(avatarId, label));
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to update avatar label: $e');
      rethrow;
    }
  }

  Future<void> moveMediaFolder(String oldName, String newName) async {
    final oldSafe = mediaFolderName(oldName);
    final newSafe = mediaFolderName(newName);
    if (oldSafe.isEmpty || newSafe.isEmpty || oldSafe == newSafe) return;

    final base = _storage.charactersDir.path;
    final oldDir = Directory(p.join(base, oldSafe));
    if (!await oldDir.exists()) return;

    final newDir = Directory(p.join(base, newSafe));
    if (!await newDir.exists()) {
      try {
        await oldDir.rename(newDir.path);
        debugPrint('[CharacterRepository] Moved media $oldSafe → $newSafe');
        return;
      } catch (_) {
        /* no-op */
      }
    }

    var conflicts = 0;
    for (final sub in const ['avatars', 'looks']) {
      final from = Directory(p.join(oldDir.path, sub));
      if (!await from.exists()) continue;
      final to = Directory(p.join(newDir.path, sub));
      if (!await to.exists()) await to.create(recursive: true);
      await for (final entity in from.list()) {
        if (entity is! File) continue;
        final dest = p.join(to.path, p.basename(entity.path));
        if (await File(dest).exists()) {
          conflicts++;
          continue;
        }
        await entity.rename(dest);
      }
      try {
        if (await from.exists() && await from.list().isEmpty) {
          await from.delete();
        }
      } catch (_) {
        /* no-op */
      }
    }
    try {
      if (await oldDir.exists() && await oldDir.list().isEmpty) {
        await oldDir.delete();
      }
    } catch (_) {
      /* no-op */
    }
    if (conflicts > 0) {
      debugPrint(
        '[CharacterRepository] Merged media $oldSafe → $newSafe with '
        '$conflicts conflict(s) left in place (safe-name collision).',
      );
    } else {
      debugPrint('[CharacterRepository] Merged media $oldSafe → $newSafe');
    }
  }

  Future<void> deleteMediaFolder(CharacterCard character) async {
    try {
      final safeName = mediaFolderName(character.name);
      final shared = _characters().any((c) => c.dbId != character.dbId && mediaFolderName(c.name) == safeName);
      if (safeName.isNotEmpty && !shared) {
        final mediaDir = Directory(p.join(_storage.charactersDir.path, safeName));
        if (await mediaDir.exists()) {
          await mediaDir.delete(recursive: true);
        }
      }
    } catch (e) {
      debugPrint('[CharacterRepository] delete media folder failed: $e');
    }
  }
}
