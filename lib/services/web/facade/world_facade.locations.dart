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
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';

class WorldLocationsRelay {
  WorldLocationsRelay(this._worlds);

  final WorldRepository _worlds;

  List<Map<String, dynamic>> parentCandidates(String forNameOrId) {
    final self = forNameOrId.isEmpty ? null : _worlds.resolveWorld(forNameOrId);
    return [
      for (final c in parentPickCandidates(self, _worlds.placeWorlds, _worlds.worldById))
        {'id': c.id, 'name': c.name, 'parentWorldId': c.parentWorldId},
    ];
  }

  List<Map<String, dynamic>> reachable(String? primaryId) {
    final setting = (primaryId == null || primaryId.isEmpty) ? null : _worlds.resolveWorld(primaryId);
    if (setting == null) return const [];
    return [
      for (final r in reachablePlaces(setting, _worlds.placeWorlds, _worlds.worldById)) {'id': r.id, 'name': r.name},
    ];
  }

  int locationCount(String id) => _worlds.placeWorlds.where((c) => c.parentWorldId == id).length;

  String? climateAuthorId(String id) => _worlds.climateAuthorFor(id)?.id;

  String? startingPlaceId(String id) {
    final start = _worlds.startingPlaceFor(id);
    return start == null || start.id == id ? null : start.id;
  }

  StartingPlaceChoice? startingChoiceFrom(Map<String, dynamic> f, World world) {
    final raw = f['startingPlace'];
    if (raw is! Map || world.parentWorldId != null) return null;
    final id = raw['placeId']?.toString() ?? '';
    if (id.isNotEmpty) return StartAtExistingPlace(id);
    final name = raw['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    return StartAtNewPlace(name, description: raw['description']?.toString() ?? '');
  }

  Future<bool> setDefaultPlace(String worldRef, String? placeRef) async {
    final world = _worlds.resolveWorld(worldRef);
    if (world == null) return false;
    final place = (placeRef == null || placeRef.isEmpty) ? null : _worlds.resolveWorld(placeRef);
    if (placeRef != null && placeRef.isNotEmpty && place == null) {
      throw StateError(kWorldDefaultPlaceOutside);
    }
    await _worlds.setDefaultPlace(world, place?.id);
    return true;
  }
}

class WorldSaveSnapshot {
  WorldSaveSnapshot._(this._world, this._prior);

  factory WorldSaveSnapshot.take(World world) => WorldSaveSnapshot._(world, (
    description: world.description,
    climateEnabled: world.climateEnabled,
    biomeId: world.biomeId,
    biomeJson: world.biomeJson,
    injectDescription: world.injectDescription,
    parentWorldId: world.parentWorldId,
    coverImage: world.coverImage,
    atmosphere: world.atmosphere,
    gravity: world.gravity,
    lorebook: world.lorebook,
  ));

  final World _world;
  final ({
    String description,
    bool climateEnabled,
    String? biomeId,
    String? biomeJson,
    bool injectDescription,
    String? parentWorldId,
    String? coverImage,
    WorldAtmosphere atmosphere,
    WorldGravity gravity,
    Lorebook lorebook,
  })
  _prior;

  void restore() {
    _world.description = _prior.description;
    _world.climateEnabled = _prior.climateEnabled;
    _world.biomeId = _prior.biomeId;
    _world.biomeJson = _prior.biomeJson;
    _world.injectDescription = _prior.injectDescription;
    _world.parentWorldId = _prior.parentWorldId;
    _world.coverImage = _prior.coverImage;
    _world.atmosphere = _prior.atmosphere;
    _world.gravity = _prior.gravity;
    _world.lorebook = _prior.lorebook;
  }
}
