// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Living Worlds repository: UUID identity, .fpworld export/import, chat
// attachment (chat_worlds), biome fields. Rename no longer cascades — refs
// are ids.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart' hide World;
import 'package:front_porch_ai/models/world.dart' as model;
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_envelopes.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/utils/utils.dart';

const kWorldNameRequired = 'Give your world a name.';

class WorldRepository extends ChangeNotifier {
  final StorageService _storageService;
  AppDatabase _db;
  final List<model.World> _worlds = [];
  bool _isLoading = false;
  CharacterRepository? _characterRepository;
  GroupChatRepository? _groupRepository;
  static const _uuid = Uuid();

  List<model.World> get worlds => List.unmodifiable(_worlds);
  bool get isLoading => _isLoading;

  List<model.World> get placeWorlds => List.unmodifiable(_worlds.where((w) => !isCharacterLinkedWorld(w)));

  WorldRepository(this._storageService, this._db) {
    _attachments = WorldChatAttachments(this, () => _db);
    _purge = CharacterLinkedWorldPurge(
      repo: this,
      db: () => _db,
      storage: _storageService,
      characters: () => _characterRepository,
      groups: () => _groupRepository,
      dropFromCache: (ids) => _worlds.removeWhere((w) => ids.contains(w.id)),
    );
    _firstLoad = loadWorlds();
  }

  late final WorldChatAttachments _attachments;
  late final CharacterLinkedWorldPurge _purge;

  late final Future<void> _firstLoad;
  Future<void> get ready => _firstLoad;

  void setCharacterRepository(CharacterRepository repo) {
    _characterRepository = repo;
    loadWorlds();
  }

  void setGroupChatRepository(GroupChatRepository repo) {
    _groupRepository = repo;
  }

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  model.World? worldById(String id) {
    for (final w in _worlds) {
      if (w.id == id) return w;
    }
    return null;
  }

  model.World? worldByName(String name) {
    for (final w in _worlds) {
      if (w.name == name) return w;
    }
    return null;
  }

  model.World? resolveWorld(String idOrName) {
    return worldById(idOrName) ?? worldByName(idOrName);
  }

  void _resolveAvatarPaths(List<model.World> worlds) {
    if (_characterRepository == null) return;
    for (final world in worlds) {
      CharacterCard? character;
      final charId = world.linkedCharacterId;
      if (charId != null && charId.isNotEmpty) {
        character = _characterRepository!.characters.where((c) => c.dbId == charId).firstOrNull;
      }
      if (character == null && world.linkedCharacterName != null) {
        character = _characterRepository!.characters.where((c) => c.name == world.linkedCharacterName).firstOrNull;
      }
      if (character != null && character.imagePath != null) {
        world.avatarPath = character.imagePath;
      }
    }
  }

  Future<void> loadWorlds() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _storageService.initialized;
      final dbWorlds = await _db.getAllWorlds();
      _worlds
        ..clear()
        ..addAll(dbWorlds.map(worldFromRow));
      _resolveAvatarPaths(_worlds);
      await _purge.maybePurge();
      await repairBarePlaceSettings(this, _db);
    } catch (e) {
      debugPrint('Error loading worlds: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<({int deleted, int skipped})> purgeCharacterLinkedWorlds() => _purge.purge();

  Future<void> renameWorld(model.World world, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || trimmed == world.name) return;
    if (await _db.getWorldByName(trimmed) != null) {
      throw StateError('A world named "$trimmed" already exists.');
    }
    world.name = trimmed;
    await _db.updateWorld(worldToCompanion(world));
    notifyListeners();
  }

  Future<void> _saveChain = Future<void>.value();

  Future<void> saveWorld(model.World world) {
    final run = _saveChain.then((_) => _saveWorld(world));
    _saveChain = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _saveWorld(model.World world) async {
    if (world.name.trim().isEmpty) throw StateError(kWorldNameRequired);
    if (world.id.isEmpty) {
      world.id = _uuid.v4();
    }
    world.linkedCharacterName = null;
    world.linkedCharacterId = null;
    if (world.description.trim().toLowerCase().startsWith('auto-imported from character card')) {
      world.description = '';
    }
    if (world.parentWorldId == null || world.parentWorldId!.isEmpty) {
      world.parentWorldId = null;
    } else {
      final rows = await _db.getAllWorlds();
      final rejection = parentRejection(
        worldId: world.id,
        parentId: world.parentWorldId,
        parents: {for (final r in rows) r.id: r.parentWorldId},
      );
      if (rejection != null) throw StateError(rejection);
    }
    final existing = await _db.getWorldById(world.id);
    if (existing != null) {
      await _db.updateWorld(worldToCompanion(world));
    } else {
      world.name = world.name.trim();
      final taken = await _db.getWorldByName(world.name);
      if (taken != null && taken.id != world.id) {
        final names = {for (final w in await _db.getAllWorlds()) w.name};
        world.name = uniqueWorldName(world.name, names.contains);
      }
      await _db.insertWorld(worldToCompanion(world));
    }

    final index = _worlds.indexWhere((w) => w.id == world.id);
    if (index != -1) {
      _worlds[index] = world;
    } else {
      _worlds.add(world);
    }
    if (world.linkedCharacterName != null || world.linkedCharacterId != null) {
      _resolveAvatarPaths([world]);
    }
    notifyListeners();
  }

  Future<int> deleteWorld(model.World world) async {
    final inside = placesInside(world, _worlds, worldById);
    await _db.deleteWorldTree([world.id, for (final p in inside) p.id]);
    final gone = {world.id, for (final p in inside) p.id};
    _worlds.removeWhere((w) => gone.contains(w.id));
    notifyListeners();
    return inside.length;
  }

  List<model.World> chainFor(String idOrName) {
    final leaf = resolveWorld(idOrName);
    if (leaf == null) return const [];
    return worldChain(leaf, worldById);
  }

  model.World? climateAuthorFor(String idOrName) => climateAuthorOf(chainFor(idOrName));

  model.World? startingPlaceFor(String idOrName) {
    final world = resolveWorld(idOrName);
    return world == null ? null : startingPlaceOf(world, worldById);
  }

  Future<void> setDefaultPlace(model.World world, String? placeId) async {
    final place = placeId == null ? null : worldById(placeId);
    if (placeId != null && (place == null || !isPlaceInside(place, world, worldById))) {
      throw StateError(kWorldDefaultPlaceOutside);
    }
    final prior = world.defaultPlaceId;
    world.defaultPlaceId = placeId;
    try {
      await saveWorld(world);
    } catch (_) {
      world.defaultPlaceId = prior;
      rethrow;
    }
  }

  Future<model.World> importWorld(File file) async {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      throw const FormatException('World file must be a JSON object');
    }
    return importWorldJson(Map<String, dynamic>.from(decoded));
  }

  Future<model.World> importWorldJson(Map<String, dynamic> json) async {
    final package = decodeFpWorld(json);
    final world = package.world;

    world.sourceId ??= world.id.isNotEmpty ? world.id : null;
    world.id = _uuid.v4();
    world.parentWorldId = null;
    world.name = uniqueWorldName(world.name, (n) => _worlds.any((w) => w.name == n));

    if (package.biome != null) {
      final biome = Biome.fromJson(package.biome!);
      if (Biome.builtInById(biome.id) != null) {
        world.biomeId = biome.id;
        world.biomeJson = null;
      } else {
        world.biomeId = biome.id;
        world.biomeJson = biome.toJsonString();
      }
    }

    final senderStar = world.defaultPlaceId;
    world.defaultPlaceId = null;
    await saveWorld(world);
    final ids = <String, String>{};
    await _envelopes.importLocations(package.locations, world.id, 1, ids: ids);
    final star = senderStar == null ? null : ids[senderStar];
    if (star != null) await setDefaultPlace(world, star);
    return world;
  }

  late final WorldEnvelopeCodec _envelopes = WorldEnvelopeCodec(this);

  Map<String, dynamic> fpWorldJson(model.World world) => _envelopes.tree(world);

  Future<void> exportFpWorld(model.World world, String outputPath) async {
    final file = File(outputPath);
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(fpWorldJson(world)));
  }

  Future<void> exportWorld(model.World world, String outputPath) async {
    final file = File(outputPath);
    await file.writeAsString(
      jsonEncode(encodeStWorldInfo(world.lorebook, name: world.name, description: world.description)),
    );
  }

  void notify() => notifyListeners();

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<List<String>> getChatWorldIds(String chatId) => _attachments.chatWorldIds(chatId);

  Future<ChatPlaceSlots> getChatWorldAttachments(String chatId) => _attachments.chatWorldAttachments(chatId);

  Future<List<model.World>> getChatWorlds(String chatId) => _attachments.chatWorlds(chatId);

  Future<void> setChatWorldAttachments(String chatId, {String? primaryId, List<String> loreIds = const []}) =>
      _attachments.setAttachments(chatId, primaryId: primaryId, loreIds: loreIds);

  Future<void> setChatWorlds(String chatId, List<String> worldIds, {bool startAtStar = true}) =>
      _attachments.setFlat(chatId, worldIds, startAtStar: startAtStar);

  Future<void> markChatWorldsDecided(String chatId) => _attachments.markDecided(chatId);

  Future<bool> backfillChatWorldsFromCharacter({
    required String chatId,
    required List<String> characterWorldRefs,
    List<String>? characterLoreRefs,
  }) => _attachments.backfillFromCharacter(
    chatId: chatId,
    characterWorldRefs: characterWorldRefs,
    characterLoreRefs: characterLoreRefs,
  );

  Future<List<String>> applyAddedCharacterWorldsToChats({
    required String characterId,
    required List<String> addedRefs,
    List<String>? addedLoreRefs,
  }) => _attachments.applyAddedCharacterWorlds(
    characterId: characterId,
    addedRefs: addedRefs,
    addedLoreRefs: addedLoreRefs,
  );

  Future<void> applyTemplateWorldsToChat(
    String chatId,
    List<String> templateWorldIds, {
    bool startAtStar = true,
    List<String>? loreRefs,
  }) => _attachments.applyTemplate(chatId, templateWorldIds, startAtStar: startAtStar, loreRefs: loreRefs);

  Future<void> setChatBiome({required String chatId, required int dayCount, required Biome biome}) =>
      _attachments.setBiome(chatId: chatId, dayCount: dayCount, biome: biome);

  Future<void> copyChatBiomeSpans(String fromChatId, String toChatId) =>
      _attachments.copyBiomeSpans(fromChatId, toChatId);

  Future<List<({int effectiveFromDay, String biomeJson})>> getChatBiomeSpanRows(String chatId) =>
      _attachments.biomeSpanRows(chatId);

  Future<Biome> biomeAt({required String chatId, required int day, Biome? worldDefault}) =>
      _attachments.biomeAt(chatId: chatId, day: day, worldDefault: worldDefault);
}
