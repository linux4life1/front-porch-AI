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

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_store.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart' show promoteLookOverPortrait;
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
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
    savePortraitSilently: (card, pixels) => updateCharacter(card, notify: false, portraitBytes: pixels),
  );
  late final _writer = CharacterCardWriter(db: () => _db, media: _media, storage: _storage, resolveImagePath: _loader.resolveImagePath);
  late final _importer = CharacterImporter(
    db: () => _db,
    storage: _storage,
    characters: () => _characters,
    findByStableId: findByStableId,
    updateCharacter: (card, source) => updateCharacter(card, importPortrait: (path: source)),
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
      if (_storage.rootPath != null) await _writer.recoverRevisions();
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
    await whenLoaded;
    character.dbId = await _writer.insert(character);
    _characters.add(character);
    notifyListeners();
  }

  Future<void> saveNewCharacter(CharacterCard character, String? portraitPath, {Uint8List? portraitBytes}) async {
    await whenLoaded;
    await _writer.saveNew(character, portraitPath, portraitBytes: portraitBytes);
    _characters.add(character);
    notifyListeners();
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

  Future<void> _updateCharacter(
    CharacterCard card, {
    required bool notify,
    String? expectedImagePath,
    Uint8List? portraitBytes,
    ({String? path})? importPortrait,
    bool retainPortraitMetadata = false,
    CharacterCard? expectedCard,
    ReviewVoiceEdit? voiceEdit,
  }) async {
    _clearCoverCache(); // avatar files may have changed under a stable key
    _bumpCoverEpoch();

    if (notify) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      await _writer.persistUpdate(
        card,
        expectedImagePath: expectedImagePath,
        portraitBytes: portraitBytes,
        importPortrait: importPortrait,
        retainPortraitMetadata: retainPortraitMetadata,
        expectedCard: expectedCard,
        voiceEdit: voiceEdit,
      );
      if (portraitBytes != null) await evictPortraitImage(File(card.imagePath!));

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
    final current = await getActiveCharacterCardById(id);
    if (current == null) return;
    final fsPath = await _writer.updatePortrait(current, _writer.absoluteImagePath(imagePath));
    card.imagePath = fsPath;
    await evictPortraitImage(File(fsPath));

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

  Future<String> deletePortraitPromotingLook(CharacterCard card) async {
    final edited = detachedCharacterForEditorSave(card);
    final promoted = await promoteLookOverPortrait(
      card: edited,
      storage: _storage,
      savePortrait: (card, pixels) => updateCharacter(card, portraitBytes: pixels),
      removeAvatar: removeAvatar,
      addLook: addLook,
    );
    card.imagePath = edited.imagePath;
    card.frontPorchExtensions = edited.frontPorchExtensions;
    return promoted;
  }
}

extension CharacterRepositoryUpdate on CharacterRepository {
  /// Index once per batch. The caller holds the editor lock for each card and
  /// sends one notification at the end, even after a partial failure.
  Future<void> Function(CharacterCard, CharacterCard) cardTypeWriter() {
    final positions = {for (final (index, card) in _characters.indexed) card.dbId: index};
    return (draft, original) async {
      await _writer.persistUpdate(draft, expectedImagePath: original.imagePath, expectedCard: original, cardTypeOnly: true);
      final id = original.dbId;
      var index = positions[id] ?? -1;
      // A delete, import or refresh may have moved this entry during I/O.
      if (index < 0 || index >= _characters.length || _characters[index].dbId != id) {
        index = _characters.indexWhere((card) => card.dbId == id);
      }
      if (index < 0) return;
      final previous = _characters[index];
      draft
        ..avatarImages = previous.avatarImages
        ..primeAvatarIndex = previous.primeAvatarIndex;
      _characters[index] = draft;
    };
  }

  Future<void> updateCharacter(
    CharacterCard card, {
    bool notify = true,
    String? expectedImagePath,
    Uint8List? portraitBytes,
    ({String? path})? importPortrait,
    CharacterCard? expectedCard,
    ReviewVoiceEdit? voiceEdit,
  }) async {
    if (card.imagePath == null && portraitBytes == null) return;
    await serializeCharacterEditorWrite(
      'character:${card.dbId ?? card.imagePath}',
      () => _updateCharacter(
        card,
        notify: notify,
        expectedImagePath: expectedImagePath,
        portraitBytes: portraitBytes,
        importPortrait: importPortrait,
        expectedCard: expectedCard,
        voiceEdit: voiceEdit,
      ),
    );
  }

  Future<void> replacePortrait(CharacterCard card, Uint8List pixels, {bool notify = true}) =>
      serializeCharacterEditorWrite('character:${card.dbId ?? card.imagePath}', () async {
        final current = card.dbId == null ? card : await getActiveCharacterCardById(card.dbId!, includeAvatars: true);
        if (current == null) throw StateError('The character being edited does not exist.');
        // Portrait encoding may assign a stable ID. Keep the saved input
        // separate so a competing same-path voice edit invalidates this write.
        final edit = current.dbId == null ? current : detachedCharacterForEditorSave(current);
        await _updateCharacter(
          edit,
          notify: notify,
          expectedImagePath: current.imagePath,
          expectedCard: current.dbId == null ? null : current,
          portraitBytes: pixels,
          retainPortraitMetadata: true,
        );
        card.imagePath = edit.imagePath;
      });
}
