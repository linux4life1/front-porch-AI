// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving a world together with its starting place: the place inside it
// where chats attached to the world begin. A world made by hand or by a
// world creator must name one; the New World dialog, the web editor and
// the World from Wiki / Character mint all save through here, so the rule
// for "create the place, star it, never leave a half" lives once.

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/models/world.dart' as model;
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_repository.dart';

const kWorldStartingPlaceRequired = 'Name the place where chats in this world start.';

const kWorldStartingPlacePick = 'Pick the place where chats in this world start.';

sealed class StartingPlaceChoice {
  const StartingPlaceChoice();
}

class StartAtExistingPlace extends StartingPlaceChoice {
  const StartAtExistingPlace(this.placeId);
  final String placeId;
}

class StartAtNewPlace extends StartingPlaceChoice {
  const StartAtNewPlace(this.name, {this.description = ''});
  final String name;
  final String description;
}

String? startingPlaceRejection(StartingPlaceChoice? choice, {required bool isNew, required bool hasPlaces}) {
  final named = switch (choice) {
    StartAtExistingPlace(:final placeId) => placeId.isNotEmpty,
    StartAtNewPlace(:final name) => name.trim().isNotEmpty,
    null => false,
  };
  if (named) return null;
  if (isNew) return kWorldStartingPlaceRequired;
  return hasPlaces ? kWorldStartingPlacePick : null;
}

Future<model.World?> saveWorldWithStartingPlace(
  WorldRepository repo,
  model.World world,
  StartingPlaceChoice? choice, {
  required bool isNew,
}) async {
  final prior = world.defaultPlaceId;
  model.World? created;
  switch (choice) {
    case StartAtExistingPlace(:final placeId):
      final place = repo.worldById(placeId);
      if (place == null || !isPlaceInside(place, world, repo.worldById)) {
        throw StateError(kWorldDefaultPlaceOutside);
      }
      world.defaultPlaceId = placeId;
    case StartAtNewPlace(:final name, :final description):
      created = model.World(
        name: name.trim(),
        description: description.trim(),
        lorebook: Lorebook(entries: []),
        climateEnabled: false,
        parentWorldId: world.id,
      );
      world.defaultPlaceId = created.id;
    case null:
      break;
  }
  try {
    await repo.saveWorld(world);
  } catch (_) {
    world.defaultPlaceId = prior;
    rethrow;
  }
  if (created == null) {
    return choice == null ? null : repo.worldById(world.defaultPlaceId!);
  }
  try {
    created.parentWorldId = world.id;
    await repo.saveWorld(created);
    return created;
  } catch (e) {
    try {
      if (isNew) {
        await repo.deleteWorld(world);
      } else {
        world.defaultPlaceId = prior;
        await repo.saveWorld(world);
      }
    } catch (undo) {
      debugPrint('starting place: could not undo the world save: $undo');
    }
    rethrow;
  }
}

List<model.World> placesInside(model.World world, List<model.World> all, model.World? Function(String id) lookup) => [
  for (final w in all)
    if (isPlaceInside(w, world, lookup)) w,
];
