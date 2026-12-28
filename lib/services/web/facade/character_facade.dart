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

import 'package:front_porch_ai/services/character_store/character_image_path.dart';
import 'package:front_porch_ai/services/character_store/character_library_loader.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../character_store/character_editor_write.dart';
import '../../character_store/bulk_card_type.dart';

import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/web/util/util.dart';
import 'package:front_porch_ai/services/web/facade/character/character.dart';

class CharacterFacade {
  CharacterFacade(this._db, this._storage, this._folders, this._chat, this._repo);

  final AppDatabase _db;
  final StorageService _storage;
  final CharacterRepository? _repo;

  BulkCardType? get bulkCardType => _repo == null ? null : BulkCardType(_db, _storage, _repo, _chat);

  List<CharacterCard> get cards => _repo?.characters ?? const [];
  final FolderService? _folders;
  final ChatService? _chat;

  String? Function(String personaId)? personaPortrait;
  UserPersonaService? importPersonas;

  String openingPreview(String text, String character) =>
      MacroResolver().resolveOpening(text, character: character.trim(), user: importPersonas?.persona.name ?? 'User');

  WorldRepository? worlds;

  Future<List<Map<String, dynamic>>> list({String? search, String? folder, String sort = 'name', String scope = 'currentFolder'}) async {
    await _repo?.whenLoaded;
    var characters = await _db.getAllCharacters();
    final msgCounts = await _db.getMessageCountsPerCharacter();
    final lastActivity = await _db.getLastActivityPerCharacter();
    final term = search?.toLowerCase();

    if (_folders != null && scope != 'allCharacters') {
      if (folder != null && folder.isNotEmpty) {
        final inFolder = scope == 'folderRecursive' ? _folders.getCharactersInFolderRecursive(folder).toSet() : _folders.getCharactersInFolder(folder).toSet();
        characters = characters.where((c) => c.imagePath != null && inFolder.contains(p.basename(c.imagePath!))).toList();
      } else if (scope != 'folderRecursive') {
        final foldered = _folders.getUnfolderedCharacterPaths();
        characters = characters.where((c) => c.imagePath == null || !foldered.contains(p.basename(c.imagePath!))).toList();
      }
    }

    // Index once so search, type ordering and the response use the same snapshot.
    final byDbId = <String, CharacterCard>{};
    for (final card in _repo?.characters ?? const <CharacterCard>[]) {
      final id = card.dbId;
      if (id != null) byDbId[id] = card;
    }
    for (final row in characters) {
      if (row.imagePath?.startsWith('$characterVoiceRevisionDirectory/') != true) continue;
      if (!_matchesSnapshot(byDbId[row.id], row)) byDbId[row.id] = await _readCardSnapshot(row);
    }

    if (term != null && term.isNotEmpty) {
      characters = searchCharacterRows(characters, term, byDbId);
    }
    sortCharacterRows(characters, sort, byDbId: byDbId, msgCounts: msgCounts, lastActivity: lastActivity);

    final placeholderIds = _placeholderPortraitIds(characters, byDbId);

    return characters
        .map(
          (c) => {
            'id': c.id,
            'name': c.name,
            'zonosAccent': ?encodeZonosAccent(byDbId[c.id]?.zonosAccent),
            'ttsVoice': ?c.ttsVoice,
            'title': byDbId[c.id]?.title ?? '',
            'cardType': byDbId[c.id]?.cardTypeLabel ?? CardMode.character.name,
            'tags': decodeJsonList(c.tags),
            'hasAvatar': c.imagePath != null && c.imagePath!.isNotEmpty,
            'placeholderPortrait': placeholderIds.contains(c.id),
            'avatarVersion': _avatarVersion(c.imagePath, c.id, byDbId),
            'folderId': c.folderId ?? '',
            'messageCount': msgCounts[c.id] ?? 0,
            'worldNames': decodeJsonList(c.worldNames),
          },
        )
        .toList();
  }

  void Function()? onPlaceholderPortraitsFound;

  Set<String> _placeholderPortraitIds(List<Character> characters, Map<String, CharacterCard> byDbId) {
    final ids = <String>{};
    final unknown = <Future<bool>>[];
    for (final c in characters) {
      final imagePath = c.imagePath;
      if (imagePath == null || imagePath.isEmpty) continue;
      final version = _avatarVersion(imagePath, c.id, byDbId);
      if (version == 0) continue; // nothing on disk to look at
      final hydrated = byDbId[c.id];
      final file = (hydrated == null ? null : _repo?.coverImageFileFor(hydrated)) ?? File(resolveStoredCharacterImage(_storage.charactersDir.path, imagePath));
      final known = PlaceholderPortraitProbe.known(file, version: version);
      if (known == true) ids.add(c.id);
      if (known == null) {
        unknown.add(PlaceholderPortraitProbe.check(file, version: version));
      }
    }
    if (unknown.isNotEmpty) {
      Future.wait(unknown).then((found) {
        if (found.contains(true)) onPlaceholderPortraitsFound?.call();
      });
    }
    return ids;
  }

  int _avatarVersion(String? imagePath, String characterId, Map<String, CharacterCard> byDbId) {
    final now = DateTime.now();
    if (now.difference(_versionsAt) > _versionTtl) {
      _versions.clear();
      _versionsAt = now;
    }
    final memo = _versions[characterId];
    if (memo != null) return memo;
    int resolve() {
      try {
        final hydrated = byDbId[characterId];
        final cover = hydrated == null ? null : _repo?.coverImageFileFor(hydrated);
        if (cover != null && cover.existsSync()) {
          return cover.statSync().modified.millisecondsSinceEpoch;
        }
        if (imagePath == null || imagePath.isEmpty) return 0;
        final f = File(resolveStoredCharacterImage(_storage.charactersDir.path, imagePath));
        return f.existsSync() ? f.statSync().modified.millisecondsSinceEpoch : 0;
      } catch (_) {
        return 0;
      }
    }

    return _versions[characterId] = resolve();
  }

  final Map<String, int> _versions = {};
  DateTime _versionsAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _versionTtl = Duration(seconds: 5);

  void invalidateAvatarVersions() => _versions.clear();

  Future<List<Map<String, dynamic>>> folders() async {
    final svc = _folders;
    if (svc == null) return const [];
    final characters = await _db.getAllCharacters();
    return folderListPayload(svc, characters, cards, _placeholderPortraitIds, _avatarVersion);
  }

  Future<bool> update(String id, Map<String, dynamic> fields, {Future<void> Function(Map<String, dynamic>)? verify}) =>
      serializeCharacterEditorWrite('character:$id', () async {
        final repo = _repo;
        if (repo == null) return false;
        final row = await (_db.select(_db.characters)..where((card) => card.id.equals(id) & card.deletedAt.isNull())).getSingleOrNull();
        if (row == null) return false;
        final original = await _readCardSnapshot(row);
        if (verify != null) await verify(await _detailFor(row, original));
        final card = detachedCharacterForEditorSave(original);
        final kitBefore = [...?card.frontPorchExtensions?.traitKit];
        applyCharacterFields(card, fields, needsSimDefault: _storage.realismSettings.needsSimDefault);
        applyCharacterWorlds(card, fields['worlds'], worlds);
        await repo.updateCharacter(card, expectedCard: original);
        await spreadNewKitEntries(_chat, card, kitBefore);
        return true;
      });

  CharacterCard? cardByDbId(String id) {
    final repo = _repo;
    if (repo == null) return null;
    for (final c in repo.characters) {
      if (c.dbId == id) return c;
    }
    return null;
  }

  Future<Map<String, dynamic>?> create(Map<String, dynamic> fields) async {
    if (_repo == null) return null;
    final card = newCharacterFromFields(fields);
    return card == null ? null : persistNewCard(card, portraitPath: portraitFromFields(fields));
  }

  Future<Map<String, dynamic>?> persistNewCard(CharacterCard card, {List<int>? portraitBytes, String? portraitPath}) async {
    final repo = _repo;
    if (repo == null) return null;
    return persistCharacterCard(repo, _storage, card, portraitBytes: portraitBytes, portraitPath: portraitPath);
  }

  String? portraitFromFields(Map<String, dynamic> fields) {
    final id = fields['portraitPersonaId']?.toString() ?? '';
    if (id.isEmpty) return null;
    final path = personaPortrait?.call(id);
    return path == null || path.isEmpty ? null : path;
  }

  Future<Map<String, dynamic>?> importBytes(List<int> bytes, String filename, {String collision = 'keepBoth', String? replaceId, String? persona}) async {
    if (_repo == null) return null;
    return CharacterImporter(
      _repo,
      _storage,
      _db,
      personas: importPersonas,
    ).importBytes(bytes, filename, collision: collision, replaceId: replaceId, persona: persona);
  }

  File? activeExpressionAvatarFile({String? participantId}) {
    final chat = _chat;
    if (chat == null || !chat.expressionsEnabled) return null;
    final activeChar = participantId == null ? chat.activeCharacter : chat.cast.where((p) => p.id == participantId).firstOrNull?.card;
    if (activeChar == null) return null;
    final avatar = chat.resolveExpressionAvatar(activeChar);
    if (avatar == null) return null;
    final safeName = activeChar.name.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
    final avatarsDir = p.join(_storage.charactersDir.path, safeName, 'avatars');
    final file = avatar.file(avatarsDir);
    return file.existsSync() ? file : null;
  }

  Future<File?> avatarFile(String id) async {
    try {
      final c = await _db.getCharacterById(id);
      final hydrated = _matchingCachedCard(c) ?? await _readCardSnapshot(c);
      final cover = _repo?.coverImageFileFor(hydrated);
      if (cover != null && cover.existsSync()) return cover;
      if (c.imagePath == null || c.imagePath!.isEmpty) return null;
      final file = File(resolveStoredCharacterImage(_storage.charactersDir.path, c.imagePath!));
      return file.existsSync() ? file : null;
    } catch (_) {
      return null;
    }
  }

  bool _matchesSnapshot(CharacterCard? card, Character row) {
    final image = card?.imagePath;
    final stored = row.imagePath;
    return (image == null ? null : storedCharacterImagePath(image)) == (stored == null ? null : storedCharacterImagePath(stored));
  }

  CharacterCard? _matchingCachedCard(Character row) {
    final card = cardByDbId(row.id);
    return _matchesSnapshot(card, row) ? card : null;
  }

  Future<CharacterCard> _readCardSnapshot(Character row) async {
    // A legacy card can have newer fields and PNG metadata at the same path.
    final card = characterFromRow(row);
    if (card.imagePath case final image?) {
      card.imagePath = resolveStoredCharacterImage(_storage.charactersDir.path, image);
      try {
        await hydrateCharacterPng(card);
      } on FileSystemException {
        // A missing portrait still leaves the row-backed fields readable.
      }
    }
    card.avatarImages = await _repo?.getAvatarImages(row.id);
    return card;
  }

  Future<Map<String, dynamic>?> detail(String id) async {
    try {
      final c = await _db.getCharacterById(id);
      return await _detailFor(c, await _readCardSnapshot(c));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _detailFor(Character c, CharacterCard inMemory) async {
    final ext = inMemory.frontPorchExtensions;
    final voice = readNarrativeVoice(inMemory);
    return {
      'id': c.id,
      'name': c.name,
      'title': inMemory.title,
      'description': c.description,
      'personality': c.personality,
      'scenario': c.scenario,
      'cardType': inMemory.cardTypeLabel,
      'behaviorInstructions': inMemory.editorRulesFor(CardMode.bot),
      'voiceCast': inMemory.voiceCast.toJson(),
      'facilitationRules': inMemory.editorRulesFor(CardMode.scenario),
      'firstMessage': c.firstMessage,
      'mesExample': c.mesExample,
      'systemPrompt': c.systemPrompt,
      'postHistoryInstructions': c.postHistoryInstructions,
      'alternateGreetings': decodeJsonList(c.alternateGreetings),
      'tags': decodeJsonList(c.tags),
      'worldNames': decodeJsonList(c.worldNames),
      'worlds': ?characterWorldsJson(inMemory, worlds),
      'lorebook': normalizeLorebookJson(c.lorebook),
      'ttsVoice': c.ttsVoice,
      'zonosAccent': encodeZonosAccent(inMemory.zonosAccent),
      'imagePath': c.imagePath,
      'realism': ext != null ? frontPorchToJson(ext, needsSimWhenSilent: _storage.realismSettings.needsSimDefault) : null,
      'narrativePerspective': voice.perspective,
      'narrativeTense': voice.tense,
      'sex': voice.sex,
      'inGroups': await groupNamesOfCharacter(_db, inMemory),
    };
  }

  Future<Map<String, dynamic>?> stats(String id) => characterStatsJson(_db, id);
}
