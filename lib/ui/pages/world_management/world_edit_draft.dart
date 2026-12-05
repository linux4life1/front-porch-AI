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

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';

class WorldEditDraft {
  WorldEditDraft(World? world, {this.startingPlaceId})
    : nameController = TextEditingController(text: world?.name ?? ''),
      descController = TextEditingController(text: world?.description ?? ''),
      customBiomeJson = world?.biomeJson,
      injectDescription = world?.injectDescription ?? true,
      climateEnabled = world?.climateEnabled ?? true,
      coverImage = world?.coverImage,
      parentWorldId = world?.parentWorldId,
      startParentWorldId = world?.parentWorldId,
      atmosphere = world?.atmosphere ?? WorldAtmosphere.breathable,
      gravity = world?.gravity ?? WorldGravity.earth,
      ambienceEnabled = world?.ambience != null || world?.customAmbience != null,
      ambience = world?.ambience,
      customAmbience = world?.customAmbience,
      editingEntries = world != null ? world.lorebook.entries.map((e) => e.clone()).toList() : <LorebookEntry>[],
      selectedBiomeId = world?.biomeJson != null ? 'custom' : (world?.biomeId ?? Biome.temperate.id) {
    _start = _fingerprint();
  }

  late String _start;

  void resetCleanBaseline() => _start = _fingerprint();

  String _fingerprint() => jsonEncode([
    nameController.text,
    descController.text,
    customBiomeJson,
    selectedBiomeId,
    injectDescription,
    climateEnabled,
    coverImage,
    parentWorldId,
    startingPlaceId,
    startNameController.text,
    startDescController.text,
    atmosphere.name,
    gravity.name,
    ambienceEnabled,
    ambience,
    customAmbience,
    [for (final e in editingEntries) e.toJson()],
  ]);

  bool get isDirty => _fingerprint() != _start;

  final TextEditingController nameController;
  final TextEditingController descController;
  String? nameError;
  String? customBiomeJson;
  String? selectedBiomeId;
  bool injectDescription;
  bool climateEnabled;
  String? coverImage;
  String? parentWorldId;
  late final String? startParentWorldId;
  bool get willReparent => parentWorldId != startParentWorldId;
  String? parentError;
  String? startingPlaceId;
  final TextEditingController startNameController = TextEditingController();
  final TextEditingController startDescController = TextEditingController();
  String? startError;
  bool revealStart = false;

  StartingPlaceChoice? get startingChoice {
    final id = startingPlaceId;
    if (id != null && id.isNotEmpty) return StartAtExistingPlace(id);
    final name = startNameController.text.trim();
    return name.isEmpty ? null : StartAtNewPlace(name, description: startDescController.text);
  }

  WorldAtmosphere atmosphere;
  WorldGravity gravity;

  bool ambienceEnabled;
  String? ambience;
  String? customAmbience;
  // library panel is expanded in the ambience section.
  bool ambienceLibraryOpen = false;
  final List<LorebookEntry> editingEntries;
}
