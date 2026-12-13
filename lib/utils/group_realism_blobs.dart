// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:convert';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/greeting_realism_seed.dart';
import 'package:front_porch_ai/services/chat/group_realism_keys.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:front_porch_ai/utils/group_member_card_seed.dart';

class GroupRealismBlobs {
  final String defaultMemberJson;

  final String baselineJson;

  const GroupRealismBlobs({required this.defaultMemberJson, required this.baselineJson});
}

GroupRealismBlobs buildGroupRealismBlobs({
  required Map<String, Map<String, dynamic>> seeds,
  required bool needsEnabled,
  required String timeOfDay,
  required int dayCount,
  String? storyStartDate,
  String? storyStartTime,
  List<String> alternateGreetings = const [],
  List<GreetingRealismSeed?> greetingSeeds = const [],
  bool afterglowEnabled = true,
  bool pocketsEnabled = true,
}) {
  final defaultMember = <String, dynamic>{
    'perChar': <String, dynamic>{},
    'timeOfDay': timeOfDay,
    'dayCount': dayCount,
    'storyStartDate': ?storyStartDate,
    'storyStartTime': ?storyStartTime,
    ..._groupOpeningAltsFragment(alternateGreetings, greetingSeeds),
    if (!afterglowEnabled) kGroupAfterglowKey: false,
    if (!pocketsEnabled) kGroupPocketsKey: false,
  };
  final baseline = <String, dynamic>{};

  seeds.forEach((id, rawSeed) {
    var seed = rawSeed;
    if (!needsEnabled) {
      seed = Map<String, dynamic>.from(seed)..remove('needs');
    }
    (defaultMember['perChar'] as Map)[id] = seed;
    final longTerm = (seed['longTermScore'] as num?)?.toInt();
    baseline[id] = {
      'affection': (seed['affection'] as num?)?.toInt() ?? 35,
      'longTermScore': ?longTerm,
      'trust': (seed['trust'] as num?)?.toInt() ?? 40,
      'emotion': (seed['emotion'] as String?) ?? 'neutral',
      'emotionIntensity': (seed['emotionIntensity'] as String?) ?? 'mild',
      'timeOfDay': timeOfDay,
      'dayCount': dayCount,
    };
  });

  return GroupRealismBlobs(defaultMemberJson: jsonEncode(defaultMember), baselineJson: jsonEncode(baseline));
}

Map<String, dynamic> defaultGroupMemberRealismSeed() => {
  ...GroupRealismKeys.freshTrust,
  'affection': 35,
  'trust': 40,
  'emotion': 'neutral',
  'emotionIntensity': 'mild',
  'timeOfDay': 'morning',
  'dayCount': 1,
  'needs': <String, int>{'hunger': 75, 'bladder': 80, 'energy': 80, 'social': 65, 'fun': 65, 'hygiene': 75, 'comfort': 70},
  'enjoysLowHygiene': false,
  'verificationEnabled': false,
  'verificationMaxReprocesses': 1,
  'verificationStrictness': 3,
  'needsDirectorAuthority': false,
  'needsPace': 'normal',
  'needsOff': <String>[],
  'needsBaselineHunger': 80,
  'needsBaselineBladder': 80,
  'needsBaselineEnergy': 80,
  'needsBaselineSocial': 80,
  'needsBaselineFun': 80,
  'needsBaselineHygiene': 80,
  'needsBaselineComfort': 80,
  'relationships': <String, int>{},
};

Map<String, Map<String, dynamic>> remapSeedsToMemberIds(Map<String, Map<String, dynamic>> seedsBySourceId, Map<String, String> idMap) {
  String mapId(String id) => idMap[id] ?? id;
  final out = <String, Map<String, dynamic>>{};
  seedsBySourceId.forEach((sourceId, seed) {
    final copy = Map<String, dynamic>.from(seed);
    final rels = copy['relationships'];
    if (rels is Map) {
      final remapped = <String, dynamic>{};
      rels.forEach((target, v) => remapped[mapId(target.toString())] = v);
      copy['relationships'] = remapped;
    }
    out[mapId(sourceId)] = copy;
  });
  return out;
}

Map<String, Map<String, dynamic>> parseGroupRealismSeeds(String defaultMemberJson) {
  if (defaultMemberJson.isEmpty || defaultMemberJson == '{}') return {};
  final decoded = jsonDecode(defaultMemberJson);
  final perChar = decoded is Map ? decoded['perChar'] : null;
  if (perChar is! Map) return {};
  return perChar.map((k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)));
}

({int dayCount, String timeOfDay, String? storyStartDate, String? storyStartTime})? parseGroupTimeSeed(String defaultMemberJson, String baselineJson) {
  Map<String, dynamic>? source;
  try {
    if (defaultMemberJson.isNotEmpty && defaultMemberJson != '{}') {
      final decoded = jsonDecode(defaultMemberJson);
      if (decoded is Map && decoded['timeOfDay'] is String) {
        source = Map<String, dynamic>.from(decoded);
      }
    }
    if (source == null && baselineJson.isNotEmpty && baselineJson != '{}') {
      final decoded = jsonDecode(baselineJson);
      if (decoded is Map && decoded.isNotEmpty && decoded.values.first is Map) {
        final first = decoded.values.first as Map;
        if (first['timeOfDay'] is String) {
          source = Map<String, dynamic>.from(first);
        }
      }
    }
  } catch (_) {
    return null;
  }
  if (source == null) return null;
  return (
    dayCount: (source['dayCount'] as num?)?.toInt() ?? 1,
    timeOfDay: source['timeOfDay'] as String,
    storyStartDate: source['storyStartDate'] as String?,
    storyStartTime: source['storyStartTime'] as String?,
  );
}

const kGroupAfterglowKey = 'afterglow';

bool groupAfterglowIn(String? blobJson) => _decodeGroupBlob(blobJson ?? '')[kGroupAfterglowKey] != false;

String withGroupAfterglow(String definitionJson, bool on) {
  if (parseGroupRealismSeeds(definitionJson).isEmpty) return definitionJson;
  return jsonEncode({..._decodeGroupBlob(definitionJson), kGroupAfterglowKey: on});
}

Map<String, dynamic> _decodeGroupBlob(String json) {
  if (json.isEmpty || json == '{}') return <String, dynamic>{};
  try {
    final decoded = jsonDecode(json);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
  } catch (_) {
    return <String, dynamic>{};
  }
}

const kGroupPocketsKey = 'pockets_enabled';

bool groupPocketsIn(String? blobJson) => _decodeGroupBlob(blobJson ?? '')[kGroupPocketsKey] != false;

String withGroupPockets(String definitionJson, bool on) {
  final decoded = _decodeGroupBlob(definitionJson);
  if (!on) {
    return jsonEncode({...decoded, kGroupPocketsKey: false});
  }
  decoded.remove(kGroupPocketsKey);
  return decoded.isEmpty ? '{}' : jsonEncode(decoded);
}

Map<String, dynamic> _groupOpeningAltsFragment(List<String> alternateGreetings, List<GreetingRealismSeed?> greetingSeeds) {
  final paired = compactGreetingPairs(alternateGreetings, greetingSeeds);
  return {
    if (paired.greetings.isNotEmpty) 'alternateGreetings': paired.greetings,
    if (paired.seeds.isNotEmpty) 'greetingSeeds': [for (final s in paired.seeds) s?.toJson()],
  };
}

({List<String> greetings, List<GreetingRealismSeed?> seeds}) parseGroupOpeningPairs(String defaultMemberJson) {
  final map = _decodeGroupBlob(defaultMemberJson);
  final greets = greetingSlotsFromRaw(map['alternateGreetings']);
  return compactGreetingPairs(greets, parseGreetingSeeds(map['greetingSeeds']));
}

List<String> parseGroupAlternateGreetings(String defaultMemberJson) {
  return parseGroupOpeningPairs(defaultMemberJson).greetings;
}

List<GreetingRealismSeed?> parseGroupGreetingSeeds(String defaultMemberJson) {
  return parseGroupOpeningPairs(defaultMemberJson).seeds;
}

bool migrateGroupRealismBlobKeys(Map<String, dynamic> blob, Iterable<CharacterCard> members) {
  var changed = false;
  void migrateNested(String key) {
    final raw = blob[key];
    if (raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    if (!migrateGroupStoreKeys(map, members)) return;
    blob[key] = map;
    changed = true;
  }

  migrateNested('perChar');
  for (final key in const [
    'authorNotes',
    'authorNoteStrengths',
    'characterSystemPrompts',
    'characterRAGPriorities',
    'objectives',
    'imported_member_objectives',
  ]) {
    migrateNested(key);
  }

  final perChar = blob['perChar'];
  if (perChar is Map) {
    final idMap = groupMemberLegacyIdMap(members);
    if (idMap.isNotEmpty) {
      for (final seed in perChar.values) {
        if (seed is! Map) continue;
        final rels = seed['relationships'];
        if (rels is! Map) continue;
        if (!rels.keys.map((k) => k.toString()).any(idMap.containsKey)) {
          continue;
        }
        seed['relationships'] = {for (final e in rels.entries) idMap[e.key.toString()] ?? e.key.toString(): e.value};
        changed = true;
      }
    }
  }
  return changed;
}

String withGroupOpeningAlts(String defaultMemberJson, {required List<String> alternateGreetings, required List<GreetingRealismSeed?> greetingSeeds}) {
  final map = _decodeGroupBlob(defaultMemberJson);
  map.remove('alternateGreetings');
  map.remove('greetingSeeds');
  map.addAll(_groupOpeningAltsFragment(alternateGreetings, greetingSeeds));
  return jsonEncode(map);
}

({bool realismOn, bool needsOn}) groupTemplateRealismOf(String defaultMemberJson) {
  final seeds = parseGroupRealismSeeds(defaultMemberJson);
  return (realismOn: seeds.isNotEmpty, needsOn: seeds.isEmpty || seeds.values.any((s) => s['needs'] is Map && (s['needs'] as Map).isNotEmpty));
}

GroupRealismBlobs switchGroupTemplateRealism({
  required String defaultMemberJson,
  required String baselineJson,
  required Iterable<String> memberIds,
  Map<String, FrontPorchExtensions?> memberCards = const {},
  required bool realismOn,
  required bool needsOn,
}) {
  final alts = parseGroupAlternateGreetings(defaultMemberJson);
  final altSeeds = parseGroupGreetingSeeds(defaultMemberJson);
  if (!realismOn) {
    return GroupRealismBlobs(
      defaultMemberJson: withGroupOpeningAlts('{}', alternateGreetings: alts, greetingSeeds: altSeeds),
      baselineJson: '{}',
    );
  }
  final seeds = <String, Map<String, dynamic>>{for (final e in parseGroupRealismSeeds(defaultMemberJson).entries) e.key: Map<String, dynamic>.from(e.value)};
  Map<String, dynamic> first(String id) => memberCards.containsKey(id) ? groupMemberStartingSeed(memberCards[id]) : defaultGroupMemberRealismSeed();
  for (final id in memberIds) {
    seeds.putIfAbsent(id, () => first(id));
  }
  if (needsOn) {
    for (final e in seeds.entries) {
      final s = e.value;
      if (s['needs'] is! Map || (s['needs'] as Map).isEmpty) {
        s['needs'] = first(e.key)['needs'];
      }
    }
  }
  final time = parseGroupTimeSeed(defaultMemberJson, baselineJson);
  return buildGroupRealismBlobs(
    afterglowEnabled: groupAfterglowIn(defaultMemberJson),
    pocketsEnabled: groupPocketsIn(defaultMemberJson),
    seeds: seeds,
    needsEnabled: needsOn,
    timeOfDay: time?.timeOfDay ?? 'morning',
    dayCount: time?.dayCount ?? 1,
    storyStartDate: time?.storyStartDate,
    storyStartTime: time?.storyStartTime,
    alternateGreetings: alts,
    greetingSeeds: altSeeds,
  );
}
