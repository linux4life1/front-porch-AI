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

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/models/fp_world_package.dart';
import 'package:front_porch_ai/models/models.dart' hide World;
import 'package:front_porch_ai/models/world.dart' as model;
import 'package:front_porch_ai/services/chat/weather_biomes.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/utils/utils.dart';

class WorldEnvelopeCodec {
  WorldEnvelopeCodec(this._repo, {int totalCap = kImportTotalCap}) : _totalCap = totalCap;

  final WorldRepository _repo;
  final int _totalCap;

  static const int kImportTotalCap = 500;

  static const int kImportDepthCap = 2;

  Map<String, dynamic> tree(model.World world) {
    final root = rootOf(world);
    return encodeFpWorld(world: root, biome: biomeFor(root), locations: subtreeEnvelopes(root));
  }

  Future<void> importLocations(
    List<Map<String, dynamic>> envelopes,
    String parentId,
    int depth, {
    Map<String, String>? ids,
  }) async {
    await _importWithBudget(envelopes, parentId, depth, _totalCap, ids);
  }

  Future<int> _importWithBudget(
    List<Map<String, dynamic>> envelopes,
    String parentId,
    int depth,
    int left,
    Map<String, String>? ids,
  ) async {
    if (envelopes.isEmpty) return left;
    if (depth > kImportDepthCap) {
      debugPrint(
        'world import: skipped ${envelopes.length} location(s) below '
        'the depth cap ($kImportDepthCap)',
      );
      return left;
    }
    const uuid = Uuid();
    for (var i = 0; i < envelopes.length; i++) {
      if (left <= 0) {
        debugPrint(
          'world import: skipped ${envelopes.length - i} location(s) at '
          'depth $depth past the total import cap ($_totalCap)',
        );
        break;
      }
      final raw = envelopes[i];
      try {
        final pkg = decodeFpWorld(raw);
        final child = pkg.world;
        final envelopeId = child.id;
        child.sourceId ??= child.id.isNotEmpty ? child.id : null;
        child.id = uuid.v4();
        final senderStar = child.defaultPlaceId;
        child.defaultPlaceId = null;
        child.parentWorldId = parentId;
        child.name = uniqueWorldName(child.name, (n) => _repo.worlds.any((w) => w.name == n));
        if (pkg.biome != null) {
          final biome = Biome.fromJson(pkg.biome!);
          child.biomeId = biome.id;
          child.biomeJson = Biome.builtInById(biome.id) != null ? null : biome.toJsonString();
        }
        await _repo.saveWorld(child);
        if (envelopeId.isNotEmpty) ids?[envelopeId] = child.id;
        left = await _importWithBudget(pkg.locations, child.id, depth + 1, left - 1, ids);
        final star = senderStar == null ? null : ids?[senderStar];
        if (star != null) await _repo.setDefaultPlace(child, star);
      } catch (e) {
        debugPrint('world import: skipped 1 location at depth $depth: $e');
      }
    }
    return left;
  }

  Map<String, dynamic>? biomeFor(model.World world) =>
      world.climateEnabled ? Biome.resolve(biomeId: world.biomeId, biomeJson: world.biomeJson).toJson() : null;

  model.World rootOf(model.World world) {
    var cur = world;
    final seen = <String>{cur.id};
    while (true) {
      final pid = cur.parentWorldId;
      if (pid == null) return cur;
      final parent = _repo.worldById(pid);
      if (parent == null || !seen.add(parent.id)) return cur;
      cur = parent;
    }
  }

  List<Map<String, dynamic>> subtreeEnvelopes(model.World parent, {int depth = 1}) {
    if (depth > 4) return const [];
    return [
      for (final child in _repo.placeWorlds.where((w) => w.parentWorldId == parent.id))
        encodeFpWorld(
          world: child,
          biome: biomeFor(child),
          locations: subtreeEnvelopes(child, depth: depth + 1),
        ),
    ];
  }
}
