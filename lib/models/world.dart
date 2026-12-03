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

import 'package:front_porch_ai/models/lorebook.dart';
import 'package:uuid/uuid.dart';

enum WorldAtmosphere { breathable, thin, unbreathable, hostile }

enum WorldGravity { earth, low, high, micro }

WorldAtmosphere worldAtmosphereFromName(String? name) =>
    WorldAtmosphere.values.asNameMap()[name?.toLowerCase()] ?? WorldAtmosphere.breathable;

WorldGravity worldGravityFromName(String? name) =>
    WorldGravity.values.asNameMap()[name?.toLowerCase()] ?? WorldGravity.earth;

bool? readWorldClimateEnabled(Map<String, dynamic> json) {
  for (final key in const ['climate_enabled', 'climateEnabled']) {
    final raw = json[key];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
  }
  return null;
}

class World {
  String id;

  String name;
  String description;
  Lorebook lorebook;

  String? biomeId;

  String? biomeJson;

  String? coverImage;

  String? sourceId;

  int formatVersion;

  String? linkedCharacterName;

  String? linkedCharacterId;

  String? avatarPath;

  bool injectDescription;

  bool climateEnabled;

  String? parentWorldId;

  bool get isLocation => parentWorldId != null;

  Map<String, dynamic> placeTraits;

  WorldAtmosphere get atmosphere => worldAtmosphereFromName(placeTraits['atmosphere']?.toString());
  set atmosphere(WorldAtmosphere v) =>
      v == WorldAtmosphere.breathable ? placeTraits.remove('atmosphere') : placeTraits['atmosphere'] = v.name;

  WorldGravity get gravity => worldGravityFromName(placeTraits['gravity']?.toString());
  set gravity(WorldGravity v) =>
      v == WorldGravity.earth ? placeTraits.remove('gravity') : placeTraits['gravity'] = v.name;

  bool get isModelMade => placeTraits['madeBy']?.toString() == 'model';

  String? get defaultPlaceId {
    final id = placeTraits['defaultPlace']?.toString() ?? '';
    return id.isEmpty ? null : id;
  }

  set defaultPlaceId(String? id) {
    if (id == null || id.isEmpty) {
      placeTraits.remove('defaultPlace');
    } else {
      placeTraits['defaultPlace'] = id;
    }
  }

  String? get ambience {
    final id = placeTraits['ambience']?.toString() ?? '';
    return id.isEmpty ? null : id;
  }

  set ambience(String? id) {
    if (id == null || id.isEmpty) {
      placeTraits.remove('ambience');
    } else {
      placeTraits['ambience'] = id;
    }
  }

  String? get customAmbience {
    final name = placeTraits['customAmbience']?.toString() ?? '';
    return name.isEmpty ? null : name;
  }

  set customAmbience(String? name) {
    if (name == null || name.isEmpty) {
      placeTraits.remove('customAmbience');
    } else {
      placeTraits['customAmbience'] = name;
    }
  }

  String? get sourceCharacterName {
    final source = placeTraits['source'];
    if (source is! Map || source['kind'] != 'character') return null;
    final name = source['name']?.toString().trim() ?? '';
    return name.isEmpty ? null : name;
  }

  World({
    String? id,
    required this.name,
    this.description = '',
    required this.lorebook,
    this.biomeId,
    this.biomeJson,
    this.coverImage,
    this.sourceId,
    this.formatVersion = 1,
    this.linkedCharacterName,
    this.linkedCharacterId,
    this.avatarPath,
    this.injectDescription = true,
    this.climateEnabled = true,
    this.parentWorldId,
    Map<String, dynamic>? placeTraits,
  }) : id = id ?? const Uuid().v4(),
       placeTraits = placeTraits ?? {};

  Map<String, dynamic> _exportPlaceTraits() {
    final traits = Map<String, dynamic>.from(placeTraits);
    traits.remove('customAmbience');
    return traits;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'lorebook': lorebook.toJson(),
      if (climateEnabled && biomeId != null) 'biome_id': biomeId,
      if (climateEnabled && biomeJson != null) 'biome_json': biomeJson,
      if (coverImage != null) 'cover_image': coverImage,
      if (sourceId != null) 'source_id': sourceId,
      'format_version': formatVersion,
      if (linkedCharacterName != null) 'linked_character_name': linkedCharacterName,
      if (linkedCharacterId != null) 'linked_character_id': linkedCharacterId,
      if (avatarPath != null) 'avatar_path': avatarPath,
      'inject_description': injectDescription,
      'climate_enabled': climateEnabled,
      if (parentWorldId != null) 'parent_world_id': parentWorldId,
      if (defaultPlaceId != null) 'default_place_id': defaultPlaceId,
      if (ambience != null) 'ambience': ambience,
      if (climateEnabled && placeTraits.isNotEmpty) 'place_traits': _exportPlaceTraits(),
    };
  }

  factory World.fromJson(Map<String, dynamic> json) {
    final String name = json['name']?.toString() ?? 'Imported World';
    final String description = json['description']?.toString() ?? '';
    final climateEnabled = readWorldClimateEnabled(json) ?? true;

    Lorebook lorebook;
    if (json['lorebook'] != null) {
      lorebook = Lorebook.fromJson(Map<String, dynamic>.from(json['lorebook'] as Map));
    } else {
      lorebook = Lorebook.fromJson(json);
    }

    final world = World(
      id: json['id']?.toString(),
      name: name,
      description: description,
      lorebook: lorebook,
      biomeId: climateEnabled ? json['biome_id']?.toString() ?? json['biomeId']?.toString() : null,
      biomeJson: climateEnabled
          ? json['biome_json'] is String
                ? json['biome_json'] as String
                : (json['biome_json'] is Map ? jsonEncode(json['biome_json']) : null)
          : null,
      coverImage: json['cover_image']?.toString() ?? json['cover']?.toString(),
      sourceId: json['source_id']?.toString() ?? json['sourceId']?.toString(),
      formatVersion: (json['format_version'] as num?)?.toInt() ?? (json['formatVersion'] as num?)?.toInt() ?? 1,
      linkedCharacterName: json['linked_character_name']?.toString(),
      linkedCharacterId: json['linked_character_id']?.toString(),
      avatarPath: json['avatar_path']?.toString(),
      injectDescription: json['inject_description'] as bool? ?? json['injectDescription'] as bool? ?? true,
      climateEnabled: climateEnabled,
      parentWorldId: json['parent_world_id']?.toString() ?? json['parentWorldId']?.toString(),
      placeTraits: climateEnabled
          ? json['place_traits'] is Map
                ? Map<String, dynamic>.from(json['place_traits'] as Map)
                : json['placeTraits'] is Map
                ? Map<String, dynamic>.from(json['placeTraits'] as Map)
                : null
          : null,
    );
    final star = json['default_place_id']?.toString() ?? json['defaultPlaceId']?.toString();
    if (star != null) world.defaultPlaceId = star;
    final ambience = json['ambience']?.toString() ?? json['ambienceId']?.toString();
    if (ambience != null) world.ambience = ambience;
    return world;
  }
}

bool attachedWorldsAllowClimate(Iterable<World> worlds) {
  for (final w in worlds) {
    if (w.climateEnabled) return true;
  }
  return false;
}
