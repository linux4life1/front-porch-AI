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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/weather_biomes.dart';
import 'package:front_porch_ai/services/chat/scene/scene_backdrop.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/services/web/util/lorebook_json.dart';
import 'package:front_porch_ai/services/web/facade/world_facade.locations.dart';
import 'package:front_porch_ai/services/web/facade/world_summary_json.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/web/facade/world_facade.chat_places.dart';
import 'package:front_porch_ai/services/web/facade/world_facade.import.dart';

class WorldFacade {
  WorldFacade(this._worlds, [this._characters, this._chat, this._groups]);

  final WorldRepository _worlds;
  final CharacterRepository? _characters;
  final ChatService? _chat;
  final GroupChatRepository? _groups;

  late final WorldImporter importer = WorldImporter(_worlds, _characters, _chat, _groups);

  Future<bool> importWorld(Map<String, dynamic> json) => importer.importWorld(json);

  Future<Map<String, dynamic>?> importLorebook(
    Map<String, dynamic> json, {
    bool dryRun = false,
    String destination = 'world',
    String? name,
    String? description,
    List<String> characterIds = const [],
  }) => importer.importLorebook(
    json,
    dryRun: dryRun,
    destination: destination,
    name: name,
    description: description,
    characterIds: characterIds,
  );

  late final WorldLocationsRelay locations = WorldLocationsRelay(_worlds);

  List<Map<String, dynamic>> parentCandidates(String forNameOrId) => locations.parentCandidates(forNameOrId);

  List<Map<String, dynamic>> reachable(String? primaryId) => locations.reachable(primaryId);

  List<Map<String, dynamic>> list() {
    final idByName = <String, String>{};
    final repo = _characters;
    if (repo != null) {
      for (final c in repo.characters) {
        final id = c.dbId;
        if (id != null) idByName.putIfAbsent(c.name, () => id);
      }
    }
    return [
      for (final w in _worlds.placeWorlds)
        worldSummaryJson(
          w,
          locations: locations,
          linkedCharacterId:
              w.linkedCharacterId ?? (w.linkedCharacterName != null ? idByName[w.linkedCharacterName!] : null),
        ),
    ];
  }

  List<Map<String, dynamic>> climates() => [
    for (final b in Biome.builtIns)
      {'id': b.id, 'displayName': b.displayName, 'description': b.description, 'feel': b.feel, 'template': b.toJson()},
  ];

  Map<String, dynamic>? detail(String nameOrId) {
    final w = _worlds.resolveWorld(nameOrId);
    if (w == null || isCharacterLinkedWorld(w)) return null;
    return worldDetailJson(w, locations: locations);
  }

  ({List<int> bytes, String contentType})? coverFor(String id) {
    final w = _worlds.worldById(id);
    final cover = w?.coverImage;
    if (cover == null || cover.isEmpty) return null;
    return sceneBackdropBytes(cover);
  }

  Future<bool> save(Map<String, dynamic> f) async {
    final name = f['name']?.toString().trim() ?? '';
    if (name.isEmpty) return false;
    final id = f['id']?.toString();
    World? existing;
    if (id != null && id.isNotEmpty) {
      existing = _worlds.worldById(id);
    }
    if (f['create'] != true) {
      existing ??= _worlds.worldByName(f['originalName']?.toString() ?? name);
    }

    final world =
        existing ??
        World(
          name: name,
          lorebook: Lorebook(entries: []),
        );
    if (existing != null && name != existing.name) {
      try {
        await _worlds.renameWorld(existing, name);
      } on StateError {
        throw StateError('A world named "$name" already exists.');
      }
    } else {
      world.name = name;
    }
    final snapshot = WorldSaveSnapshot.take(world);

    world.description = f['description']?.toString() ?? '';
    if (f.containsKey('climateEnabled')) {
      world.climateEnabled = f['climateEnabled'] == true;
    }
    if (world.climateEnabled && !_applyClimate(world, f)) {
      snapshot.restore();
      throw StateError(
        'The custom climate is not valid — fix overlapping or missing '
        'season data.',
      );
    }
    if (f.containsKey('injectDescription')) {
      world.injectDescription = f['injectDescription'] == true;
    }
    if (f.containsKey('sourceId')) {
      final sourceId = f['sourceId']?.toString().trim() ?? '';
      world.sourceId = sourceId.isEmpty ? null : sourceId;
    }
    if (f['placeTraits'] is Map) {
      world.placeTraits.addAll(Map<String, dynamic>.from(f['placeTraits'] as Map));
    }
    if (f.containsKey('ambience')) {
      final ambience = f['ambience']?.toString().trim() ?? '';
      world.ambience = ambience.isEmpty ? null : ambience;
    }
    if (f.containsKey('customAmbience')) {
      final custom = f['customAmbience']?.toString().trim() ?? '';
      world.customAmbience = custom.isEmpty ? null : custom;
    }
    if (f.containsKey('parentWorldId')) {
      final parent = f['parentWorldId']?.toString().trim();
      world.parentWorldId = (parent == null || parent.isEmpty) ? null : parent;
    }
    if (f.containsKey('coverImage')) {
      final raw = f['coverImage']?.toString();
      world.coverImage = (raw == null || raw.isEmpty) ? null : raw;
    }
    if (world.climateEnabled) {
      if (f.containsKey('atmosphere')) {
        world.atmosphere = worldAtmosphereFromName(f['atmosphere']?.toString());
      }
      if (f.containsKey('gravity')) {
        world.gravity = worldGravityFromName(f['gravity']?.toString());
      }
    }
    if (f['entries'] != null) {
      world.lorebook = buildLorebookFromJson(f['entries'], bookFields: f) ?? Lorebook(entries: []);
    }
    try {
      await saveWorldWithStartingPlace(_worlds, world, locations.startingChoiceFrom(f, world), isNew: existing == null);
    } catch (e) {
      snapshot.restore();
      rethrow;
    }
    return true;
  }

  Future<bool> delete(String nameOrId, {void Function(int placesDeleted)? onPlacesDeleted}) async {
    final w = _worlds.resolveWorld(nameOrId);
    if (w == null) return false;
    final gone = await _worlds.deleteWorld(w);
    onPlacesDeleted?.call(gone);
    return true;
  }

  Map<String, dynamic>? exportWorld(String nameOrId) {
    final w = _worlds.resolveWorld(nameOrId);
    if (w == null) return null;
    return _worlds.fpWorldJson(w);
  }

  late final WorldChatPlacesRelay _places = WorldChatPlacesRelay(_worlds, _chat, locations);

  Map<String, dynamic> chatPlaces() => _places.chatPlaces();

  Future<Map<String, dynamic>> setChatPlaces(List<String> worldIds, {String? primaryId, List<String>? loreIds}) =>
      _places.setChatPlaces(worldIds, primaryId: primaryId, loreIds: loreIds);

  Future<Map<String, dynamic>> setChatClimate(String biomeId) => _places.setChatClimate(biomeId);

  List<String> climateErrors(Map<String, dynamic> json) {
    try {
      return Biome.fromJson(json).validate();
    } catch (_) {
      return const ['Could not read that climate'];
    }
  }

  bool _applyClimate(World world, Map<String, dynamic> f) {
    final custom = f['biomeId'] == 'custom' || f['biome'] is Map;
    if (!custom) {
      if (f.containsKey('biomeId')) {
        world.biomeId = f['biomeId']?.toString();
        world.biomeJson = null;
      }
      return true;
    }
    Map<String, dynamic>? map;
    final raw = f['biome'];
    if (raw is Map) map = Map<String, dynamic>.from(raw);
    final biome = map != null ? Biome.fromJson(map) : Biome.tryParse(f['biomeJson']?.toString());
    if (biome == null || biome.validate().isNotEmpty) return false;
    world.biomeId = null;
    world.biomeJson = biome.toJsonString();
    return true;
  }
}
