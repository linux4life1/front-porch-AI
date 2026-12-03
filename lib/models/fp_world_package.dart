// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Portable world package (.fpworld) — a place with lore (+ optional biome).
// See docs/design/living-worlds.md. Envelope is Stoop-ready; biome may be null
// until the world carries a climate.

import 'dart:convert';

import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/models/world.dart';

const int kFpWorldFormatVersion = 1;

Map<String, dynamic> encodeFpWorld({
  required World world,
  Map<String, dynamic>? biome,
  String? author,
  String? appVersion,
  List<Map<String, dynamic>>? locations,
}) {
  final loreJson = world.lorebook.toJson();
  final traits = Map<String, dynamic>.from(world.placeTraits)..remove('customAmbience');
  return {
    'formatVersion': kFpWorldFormatVersion,
    'id': world.id,
    'name': world.name,
    'description': world.description,
    if (world.coverImage != null && world.coverImage!.isNotEmpty) 'cover': world.coverImage,
    'lorebook': loreJson,
    'lorebooks': [loreJson],
    if (world.climateEnabled) 'biome': biome,
    'climate_enabled': world.climateEnabled,
    if (world.climateEnabled && traits.isNotEmpty) 'place_traits': traits,
    if (locations != null && locations.isNotEmpty) 'locations': locations,
    if (world.defaultPlaceId != null) 'default_place_id': world.defaultPlaceId,
    if (world.ambience != null) 'ambience': world.ambience,

    'meta': {
      if (author != null && author.isNotEmpty) 'author': author,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      if (appVersion != null && appVersion.isNotEmpty) 'appVersion': appVersion,
      if (world.sourceId != null) 'sourceId': world.sourceId,
    },
  };
}

String encodeFpWorldString({required World world, Map<String, dynamic>? biome, String? author, String? appVersion}) =>
    const JsonEncoder.withIndent(
      '  ',
    ).convert(encodeFpWorld(world: world, biome: biome, author: author, appVersion: appVersion));

class FpWorldPackage {
  final World world;
  final Map<String, dynamic>? biome;
  final int formatVersion;

  const FpWorldPackage({
    required this.world,
    this.biome,
    this.formatVersion = kFpWorldFormatVersion,
    this.locations = const [],
  });

  final List<Map<String, dynamic>> locations;
}

FpWorldPackage decodeFpWorld(Map<String, dynamic> json) {
  final isEnvelope =
      json.containsKey('formatVersion') ||
      (json.containsKey('id') &&
          json.containsKey('name') &&
          (json.containsKey('lorebook') || json.containsKey('lorebooks')));

  if (!isEnvelope) {
    final world = World.fromJson(json);
    return FpWorldPackage(world: world, biome: null, formatVersion: 0);
  }

  final formatVersion = (json['formatVersion'] as num?)?.toInt() ?? 1;
  final id = json['id']?.toString();
  final name = json['name']?.toString() ?? 'Imported World';
  final description = json['description']?.toString() ?? '';
  final cover = json['cover']?.toString();

  Lorebook lorebook;
  if (json['lorebooks'] is List && (json['lorebooks'] as List).isNotEmpty) {
    final books = <Lorebook>[];
    for (final item in json['lorebooks'] as List) {
      if (item is Map<String, dynamic>) {
        books.add(Lorebook.fromJson(item));
      } else if (item is Map) {
        books.add(Lorebook.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    if (books.isEmpty) {
      lorebook = Lorebook(entries: []);
    } else if (books.length == 1) {
      lorebook = books.first;
    } else {
      lorebook = Lorebook(
        entries: [for (final b in books) ...b.entries],
        scanDepth: books.first.scanDepth,
        tokenBudget: books.first.tokenBudget,
        recursiveScanning: books.first.recursiveScanning,
      );
    }
  } else if (json['lorebook'] is Map) {
    lorebook = Lorebook.fromJson(Map<String, dynamic>.from(json['lorebook'] as Map));
  } else {
    lorebook = Lorebook(entries: []);
  }

  final climateEnabled = readWorldClimateEnabled(json) ?? true;
  Map<String, dynamic>? biome;
  final rawBiome = json['biome'];
  if (climateEnabled && rawBiome is Map) {
    biome = Map<String, dynamic>.from(rawBiome);
  }

  final meta = json['meta'] is Map ? Map<String, dynamic>.from(json['meta'] as Map) : <String, dynamic>{};

  return FpWorldPackage(
    formatVersion: formatVersion,
    biome: biome,
    world:
        World(
            id: id,
            name: name,
            description: description,
            lorebook: lorebook,
            coverImage: cover,
            sourceId: meta['sourceId']?.toString() ?? id,
            formatVersion: formatVersion,
            climateEnabled: climateEnabled,
            placeTraits: climateEnabled && json['place_traits'] is Map
                ? (Map<String, dynamic>.from(json['place_traits'] as Map)..remove('customAmbience'))
                : null,
          )
          ..defaultPlaceId = json['default_place_id']?.toString()
          ..ambience = json['ambience']?.toString() ?? json['ambienceId']?.toString(),
    locations: [
      for (final item in json['locations'] is List ? json['locations'] as List : const [])
        if (item is Map) Map<String, dynamic>.from(item),
    ],
  );
}
