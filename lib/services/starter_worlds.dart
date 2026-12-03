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
//
// Starter worlds: a handful of original example worlds with places inside
// them, bundled as ordinary .fpworld envelopes under assets/worlds/starter
// (written by tools/gen_starter_worlds.mjs). Nothing is seeded: the Worlds
// page (desktop and web) lists the index and adds one on request through
// WorldRepository.importWorldJson, the same path a picked .fpworld file
// takes, so a starter becomes an ordinary editable, deletable world.

import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:front_porch_ai/models/world.dart' as model;
import 'package:front_porch_ai/services/world_repository.dart';

class StarterWorldInfo {
  const StarterWorldInfo({
    required this.id,
    required this.name,
    required this.blurb,
    required this.climate,
    required this.customClimate,
    required this.places,
    required this.ownClimates,
    required this.loreEntries,
  });

  final String id;
  final String name;
  final String blurb;

  final String climate;

  final bool customClimate;

  final int places;

  final int ownClimates;

  final int loreEntries;

  factory StarterWorldInfo.fromJson(Map<String, dynamic> json) {
    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    return StarterWorldInfo(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      blurb: json['blurb']?.toString() ?? '',
      climate: json['climate']?.toString() ?? '',
      customClimate: json['customClimate'] == true,
      places: count('places'),
      ownClimates: count('ownClimates'),
      loreEntries: count('loreEntries'),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'blurb': blurb,
    'climate': climate,
    'customClimate': customClimate,
    'places': places,
    'ownClimates': ownClimates,
    'loreEntries': loreEntries,
  };
}

class StarterWorlds {
  StarterWorlds(this._repo, {AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final WorldRepository _repo;
  final AssetBundle _bundle;

  static const kAssetDir = 'assets/worlds/starter';

  static String sourceIdFor(String id) => 'starter-$id';

  Future<List<StarterWorldInfo>>? _index;

  final Map<String, Future<model.World>> _adding = {};

  Future<List<StarterWorldInfo>> index() {
    return _index ??= _readIndex().catchError((Object e, StackTrace st) {
      _index = null;
      Error.throwWithStackTrace(e, st);
    });
  }

  Future<List<StarterWorldInfo>> _readIndex() async {
    final raw = jsonDecode(await _bundle.loadString('$kAssetDir/index.json', cache: false));
    final rows = raw is Map ? raw['worlds'] : null;
    if (rows is! List) {
      throw const FormatException('starter index has no worlds list');
    }
    return [
      for (final row in rows)
        if (row is Map) StarterWorldInfo.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<bool> has(String id) async => (await index()).any((w) => w.id == id);

  Future<Map<String, dynamic>> package(String id) async {
    if (!await has(id)) {
      throw ArgumentError.value(id, 'id', 'not a starter world');
    }
    final raw = jsonDecode(await _bundle.loadString('$kAssetDir/$id.fpworld', cache: false));
    if (raw is! Map) {
      throw FormatException('starter world $id is not a JSON object');
    }
    return Map<String, dynamic>.from(raw);
  }

  bool isAdded(String id) => _repo.placeWorlds.any((w) => w.parentWorldId == null && w.sourceId == sourceIdFor(id));

  Future<model.World> add(String id) {
    final pending = _adding[id];
    if (pending != null) return pending;
    final run = _import(id).whenComplete(() {
      _adding.remove(id);
    });
    _adding[id] = run;
    return run;
  }

  Future<model.World> _import(String id) async => _repo.importWorldJson(await package(id));
}
