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

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_store.dart';
import 'package:front_porch_ai/services/character_store/character_image_path.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart' show promoteLookOverPortrait;
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/utils/utils.dart';

class CharacterRepository extends ChangeNotifier {
  AppDatabase _db;
  final StorageService _storage;
  final List<CharacterCard> _characters = [];
  bool _isLoading = false;

  @visibleForTesting
  static Future<void> Function()? debugPauseLoad;

  Future<void>? _loadInFlight;
  bool _reloadAfterFlight = false;

  List<CharacterCard> get characters => List.unmodifiable(_characters);
  bool get isLoading => _isLoading;

  Future<void> get whenLoaded => _loadInFlight ?? Future<void>.value();

  bool get libraryLoaded => _libraryLoaded;
  bool _libraryLoaded = false;

  List<String> get allTags {
    final tags = <String>{};
    for (final c in _characters) {
      tags.addAll(c.tags);
    }
    final sorted = tags.toList()..sort();
    return sorted;
  }

  Future<CharacterCard?> getCharacterCardById(String id) async {
    for (final c in _characters) {
      if (c.dbId == id) return c;
    }
    try {
      final row = await _db.getCharacterById(id);
      final card = characterFromRow(row);
      if (card.imagePath case final path?) {
        card.imagePath = _loader.resolveImagePath(path);
        try {
          await hydrateCharacterPng(card);
        } catch (error) {
          debugPrint('[CharacterRepository] Failed to load PNG for ${card.name}: $error');
        }
      }
      return card;
    } catch (_) {
      return null;
    }
  }

  Future<CharacterCard?> getActiveCharacterCardById(String id, {bool includeAvatars = false}) async {
    final card = await _writer.activeCardById(id, _characters);
    if (card != null && includeAvatars) card.avatarImages = await _media.avatarImages(id);
    return card;
  }
  CharacterMediaStore get batchMedia => _media;

  CharacterRepository(this._db, this._storage) {
    loadCharacters();
  }

  late final _loader = CharacterLibraryLoader(_storage);
  late final _media = CharacterMediaStore(
    db: () => _db,
    storage: _storage,
    characters: () => _characters,
    cardById: getCharacterCardById,
    saveCardSilently: (card) => updateCharacter(card, notify: false),
  );
  late final _writer = CharacterCardWriter(db: () => _db, media: _media, resolveImagePath: _loader.resolveImagePath);
  late final _importer = CharacterImporter(
    db: () => _db,
    storage: _storage,
    characters: () => _characters,
    findByStableId: findByStableId,
    updateCharacter: (card) => updateCharacter(card),
    clearGalleryLooks: clearGalleryLooks,
    addToLibrary: _characters.add,
  );

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  Future<void> loadCharacters() {
    if (_loadInFlight != null) {
      _reloadAfterFlight = true;
      return _loadInFlight!;
    }
    _loadInFlight = _loadPasses();
    return _loadInFlight!;
  }

  Future<void> _loadPasses() async {
    try {
      do {
        _reloadAfterFlight = false;
        await _loadCharactersOnce();
      } while (_reloadAfterFlight);
    } finally {
      _loadInFlight = null;
    }
  }

  Future<void> _loadCharactersOnce() async {
    if (_isLoading) return;

    _clearCoverCache();

    _isLoading = true;
    notifyListeners();
    final pause = debugPauseLoad;
    if (pause != null) await pause();
    final traceStart = DateTime.now();

    try {
      _libraryLoaded = await _loader.loadInto(_db, _characters);
    } catch (e) {
      _libraryLoaded = false;
      debugPrint('[CharacterRepository] Error loading characters from DB: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
      StartupTrace.mark(
        'CharacterRepository.loadCharacters DONE — ${_characters.length} chars'
        ' in ${DateTime.now().difference(traceStart).inMilliseconds}ms'
        ' (home grid is now populated)',
      );
    }
  }

  Future<int> cleanOrphanedPngs() async {
    if (isLoading) return 0;
    return _loader.cleanOrphanedPngs(_characters);
  }

  List<CharacterCard> charactersWithName(String name) {
    return _characters.where((c) => c.name == name).toList(growable: false);
  }

  CharacterCard? findByStableId(String? stableId) {
    if (stableId == null || stableId.isEmpty) return null;
    for (final c in _characters) {
      if (c.frontPorchExtensions?.stableId == stableId) return c;
    }
    return null;
  }

  void notifyCharactersChanged() {
    _clearCoverCache();
    _bumpCoverEpoch();
    notifyListeners();
  }

  late final _covers = CharacterCoverCache(_storage);

  int coverEpoch = 0;

  void _clearCoverCache() => _covers.clear();

  void _bumpCoverEpoch() => coverEpoch++;

  File? coverImageFileFor(CharacterCard card) => _covers.fileFor(card, epoch: coverEpoch);

  Future<void> addCharacter(CharacterCard character) async {
    character.dbId = await _writer.insert(character);
    _characters.add(character);
    notifyListeners();
  }

  Future<void> saveNewCharacter(CharacterCard character, String? portraitPath) async {
    if (CharacterVoiceSave.current == null) {
      await V2CardService().saveCardAsPng(character, character.imagePath!, portraitPath);
      await addCharacter(character);
      return;
    }
    final originalPath = character.imagePath;
    character.imagePath = await _writer.stageCardRevision(character, portraitPath);
    try {
      await addCharacter(character);
    } catch (_) {
      await _writer.discardUncommittedRevision(character.imagePath!);
      character.imagePath = originalPath;
      rethrow;
    }
  }

  Future<void> deleteCharacter(CharacterCard character, {WorldRepository? worldRepo, Directory? chatsDir}) =>
      serializeCharacterEditorWrite('character:${character.dbId ?? character.imagePath}', () async {
        final id = character.dbId;
        final current = id == null ? character : await getActiveCharacterCardById(id);
        if (current == null) return;
        await _writer.deleteStored(current, worldRepo: worldRepo, chatsDir: chatsDir);
        _clearCoverCache();
        _characters.removeWhere((item) => id == null ? identical(item, character) : item.dbId == id);
        notifyListeners();
      });

  Future<int> deleteCharacters(
    List<CharacterCard> cards, {
    WorldRepository? worldRepo,
    Directory? chatsDir,
    void Function(int done, int total)? onProgress,
  }) async {
    var done = 0;
    for (final card in cards) {
      await deleteCharacter(card, worldRepo: worldRepo, chatsDir: chatsDir);
      done++;
      onProgress?.call(done, cards.length);
    }
    return done;
  }

  Future<void> _updateCharacter(CharacterCard card, {required bool notify, String? expectedImagePath}) async {
    _clearCoverCache(); // avatar files may have changed under a stable key
    _bumpCoverEpoch();

    if (notify) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      await _writer.persistUpdate(card, expectedImagePath: expectedImagePath);

      final index = _characters.indexWhere((c) => (card.dbId != null && c.dbId == card.dbId) || (card.imagePath != null && c.imagePath == card.imagePath));
      if (index != -1) {
        _characters[index] = card;
      }
      if (notify) notifyListeners();
    } catch (e) {
      print('Error updating character: $e');
      rethrow;
    } finally {
      if (notify) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> updateCharacterImagePathOnly(CharacterCard card, {bool notify = true}) =>
      serializeCharacterEditorWrite('character:${card.dbId ?? card.imagePath}', () => _updateImagePath(card, notify: notify));

  Future<void> _updateImagePath(CharacterCard card, {required bool notify}) async {
    final id = card.dbId;
    final imagePath = card.imagePath;
    if (id == null || imagePath == null) return;

    _clearCoverCache();
    _bumpCoverEpoch();
    var fsPath = _writer.absoluteImagePath(imagePath);
    final current = await getActiveCharacterCardById(id);
    if (current == null) return;
    final currentPath = current.imagePath;
    if (currentPath != null && storedCharacterImagePath(currentPath).startsWith('$characterVoiceRevisionDirectory/') && currentPath != fsPath) {
      // A portrait operation can finish against a path it captured before
      // voice Save. Keep the committed card metadata and apply only its pixels.
      fsPath = await _writer.stageCardRevision(current, fsPath);
    }
    card.imagePath = fsPath;
    await evictPortraitImage(File(fsPath));
    await _db.updateCharacterImagePath(id, storedCharacterImagePath(fsPath));

    final index = _characters.indexWhere((candidate) => candidate.dbId == id);
    if (index != -1) {
      _characters[index].imagePath = fsPath;
    }
    if (notify) notifyListeners();
  }

  Future<void> setCharacterImagePath(CharacterCard card, String imagePath) async {
    card.imagePath = imagePath;
    await evictPortraitImage(File(_writer.absoluteImagePath(imagePath)));
    await updateCharacter(card);
  }

  Future<List<String>> getMemorySources(String characterDbId) => _writer.memorySources(characterDbId);

  Future<void> setMemorySources(String characterDbId, List<String> sources) => _writer.setMemorySources(characterDbId, sources);

  Future<CharacterCard?> importCharacter(File file, {CharacterCard? forceReplaceTarget}) =>
      _whileLoading(() => _importer.importFile(file, forceReplaceTarget: forceReplaceTarget));

  Future<Map<String, dynamic>> importCharacters(
    List<File> files, {
    void Function(int current, int total, String name, String? error)? onProgress,
    bool Function()? isCancelled,
  }) => CharacterImporter.importAll(files, importOne: importCharacter, onProgress: onProgress, isCancelled: isCancelled);

  Future<CharacterCard?> duplicateCharacter(
    CharacterCard card, {
    String? targetDirOverride,
    String? forcedBasename,
    bool skipLibraryInsert = false,
    String? newNameOverride,
  }) => _whileLoading(() async {
    try {
      return await _importer.duplicate(
        card,
        targetDirOverride: targetDirOverride,
        forcedBasename: forcedBasename,
        skipLibraryInsert: skipLibraryInsert,
        newNameOverride: newNameOverride,
      );
    } catch (e) {
      debugPrint('[Duplicate] Error duplicating character: $e');
      rethrow;
    }
  });

  Future<T> _whileLoading<T>(Future<T> Function() body) async {
    _isLoading = true;
    notifyListeners();
    try {
      return await body();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<AvatarImage>> getAvatarImages(String characterId) => _media.avatarImages(characterId);

  Future<String> addAvatar(String characterId, String characterName, Uint8List imageBytes, String? label) =>
      _media.addAvatar(characterId, characterName, imageBytes, label);

  Future<String> addLook(String characterId, String characterName, Uint8List imageBytes) => _media.addLook(characterId, characterName, imageBytes);

  Future<void> clearGalleryLooks(String characterId) async {
    for (final img in await getAvatarImages(characterId)) {
      if (img.isLook) await removeAvatar(characterId, img.id);
    }
  }

  Future<void> removeAvatar(String characterId, String avatarId) => _media.removeAvatar(characterId, avatarId);

  Future<void> setPrimeAvatar(String characterId, int primeIndex) => _media.setPrimeAvatar(characterId, primeIndex);

  Future<void> updateAvatarLabel(String avatarId, String label) => _media.updateAvatarLabel(avatarId, label);

  Future<String> deletePortraitPromotingLook(CharacterCard card) =>
      promoteLookOverPortrait(card: card, storage: _storage, updateCharacter: updateCharacter, removeAvatar: removeAvatar, addLook: addLook);
}

extension CharacterRepositoryUpdate on CharacterRepository {
  Future<void> updateCharacter(CharacterCard card, {bool notify = true, String? expectedImagePath}) async {
    if (card.imagePath == null) return;
    await serializeCharacterEditorWrite(
      'character:${card.dbId ?? card.imagePath}',
      () => _updateCharacter(card, notify: notify, expectedImagePath: expectedImagePath),
    );
  }
}
