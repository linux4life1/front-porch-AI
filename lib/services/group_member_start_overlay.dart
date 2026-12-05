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

import 'dart:convert';

import 'package:front_porch_ai/utils/group_realism_blobs.dart';
import 'package:front_porch_ai/models/character/front_porch_extensions.dart';
import 'package:front_porch_ai/utils/group_member_card_seed.dart';

const kGroupStartingFeelingsKey = 'startingFeelings';

typedef OverlayMember = ({String mid, FrontPorchExtensions? ext});

Map<String, Map<String, int>> startingFeelingsIn(String definitionJson) {
  try {
    final raw = jsonDecode(definitionJson);
    final feelings = raw is Map ? raw[kGroupStartingFeelingsKey] : null;
    if (feelings is! Map) return {};
    return {
      for (final e in feelings.entries)
        if (e.value is Map)
          '${e.key}': {
            for (final r in (e.value as Map).entries)
              if (r.value is num) '${r.key}': (r.value as num).toInt(),
          },
    };
  } catch (_) {
    return {};
  }
}

String withStartingFeeling(String definitionJson, {required String from, required String to, required int score}) {
  Map<String, dynamic> map;
  try {
    final raw = jsonDecode(definitionJson);
    map = raw is Map ? Map<String, dynamic>.from(raw) : {};
  } catch (_) {
    map = {};
  }
  final all = startingFeelingsIn(definitionJson);
  all[from] = {...?all[from], to: score.clamp(-300, 300)};
  map[kGroupStartingFeelingsKey] = all;
  return jsonEncode(map);
}

Map<String, Map<String, dynamic>> memberStartSeeds(
  Map<String, Map<String, dynamic>> stored,
  Iterable<OverlayMember> members, {
  required String definitionJson,
}) {
  final out = <String, Map<String, dynamic>>{};
  final feelings = startingFeelingsIn(definitionJson);
  for (final m in members) {
    final ext = m.ext;
    if (ext == null) {
      final legacy = stored[m.mid] ?? (stored.isEmpty ? null : defaultGroupMemberRealismSeed());
      if (legacy != null) out[m.mid] = Map<String, dynamic>.of(legacy);
      continue;
    }
    if (!ext.realismEnabled) continue;
    final seed = <String, dynamic>{...?stored[m.mid], ...groupMemberStartingSeed(ext)};
    if (ext.needsSimChoice == false) seed.remove('needs');
    final rels = <String, int>{
      for (final r in ((stored[m.mid]?['relationships'] as Map?) ?? const {}).entries)
        if (r.value is num) '${r.key}': (r.value as num).toInt(),
      ...?feelings[m.mid],
    };
    if (rels.isNotEmpty) seed['relationships'] = rels;
    out[m.mid] = seed;
  }
  return out;
}
