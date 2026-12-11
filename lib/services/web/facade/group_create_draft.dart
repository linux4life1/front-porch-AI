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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'character/character_card_edits.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/web/facade/group_member_seed.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GroupCreateDraft {
  GroupCreateDraft.fromBody(Map<String, dynamic> body)
    : autoAdvance = body['autoAdvance'] == true,
      directorMode = body['directorMode'] == true,
      inheritCharacterLorebooks = body['inheritCharacterLorebooks'] == true,
      chaosModeEnabled = body['chaosModeEnabled'] == true,
      chaosNsfwEnabled = body['chaosNsfwEnabled'] == true,
      scenario = _text(body['scenario']),
      firstMessage = _text(body['firstMessage']),
      memberPrompts = _stringMap(body['memberPrompts']),
      memberVoices = {for (final e in _stringMap(body['memberVoices']).entries) e.key: e.value.trim()},
      memberAccents = _accentPicks(body['memberAccents']),
      memberStartsAway = _boolMap(body['memberStartsAway']),
      groupLore = _lore(body['groupLore']),
      greetings = compactGreetingPairs(greetingSlotsFromRaw(body['alternateGreetings']), parseGreetingSeeds(body['greetingSeeds'])),
      _realism = body['realism'] is Map ? Map<String, dynamic>.from(body['realism'] as Map) : const {};

  final bool autoAdvance;
  final bool directorMode;
  final bool inheritCharacterLorebooks;

  final bool chaosModeEnabled;
  final bool chaosNsfwEnabled;
  final String scenario;
  final String firstMessage;

  final Map<String, String> memberPrompts;

  final Map<String, String> memberVoices;
  final Map<String, ZonosAccent?> memberAccents;

  static Map<String, ZonosAccent?> _accentPicks(Object? value) {
    if (value == null) return {};
    if (value is! Map<String, dynamic>) throw const FormatException('Invalid member accents');
    return value.map((id, accent) => MapEntry(id, validateZonosAccent({'zonosAccent': accent})));
  }

  final Map<String, bool> memberStartsAway;
  final List<LorebookEntry> groupLore;

  final ({List<String> greetings, List<GreetingRealismSeed?> seeds}) greetings;
  final Map<String, dynamic> _realism;

  bool get realismEnabled => _realism['enabled'] != false;
  bool get needsEnabled => _realism['needsEnabled'] != false;

  bool get afterglowEnabled => _realism['afterglow'] != false;

  String get timeOfDay {
    final t = _realism['timeOfDay'];
    return t is String && StoryClock.periods.contains(t) ? t : 'morning';
  }

  int get dayCount {
    final d = _realism['dayCount'];
    return d is num && d >= 1 ? d.toInt() : 1;
  }

  String? get storyStartDate {
    final v = _realism['storyStartDate'];
    return v is String && StoryClock.parse(v.trim()) != null ? v.trim() : null;
  }

  String? get storyStartTime {
    final v = _realism['storyStartTime'];
    return v is String && StoryClock.parseHHMM(v) != null ? v.trim() : null;
  }

  String? memberExtensionsJson(CharacterCard source) {
    final fp = groupMemberExtensions(
      source,
      memberSeedOverrides(_realism['members'], source.dbId),
      realismEnabled: realismEnabled,
      startsAway: memberStartsAway[source.dbId],
    );
    return fp == null ? null : jsonEncode(fp.toJson());
  }

  GroupRealismBlobs? realismBlobs(Iterable<CharacterCard> sources, Map<String, String> idMap) {
    if (!realismEnabled) return null;
    final rels = _realism['relationships'] is Map ? _realism['relationships'] as Map : const {};
    final seeds = <String, Map<String, dynamic>>{};
    for (final source in sources) {
      final libId = source.dbId;
      if (libId == null || !idMap.containsKey(libId)) continue;
      final seed = groupMemberStartingSeed(source.frontPorchExtensions, memberSeedOverrides(_realism['members'], libId));
      final r = rels[libId];
      seed['relationships'] = <String, int>{
        if (idMap.length <= 4 && r is Map)
          for (final e in r.entries)
            if (e.value is num && idMap.containsKey(e.key) && e.key != libId) e.key.toString(): (e.value as num).toInt().clamp(-300, 300),
      };
      seeds[libId] = seed;
    }
    return buildGroupRealismBlobs(
      seeds: remapSeedsToMemberIds(seeds, idMap),
      needsEnabled: needsEnabled,
      afterglowEnabled: afterglowEnabled,
      timeOfDay: timeOfDay,
      dayCount: dayCount,
      storyStartDate: storyStartDate,
      storyStartTime: storyStartTime,
    );
  }

  Map<String, String> promptsFor(Map<String, String> idMap) => {
    for (final e in memberPrompts.entries)
      if (idMap[e.key] case final mid? when e.value.trim().isNotEmpty) mid: e.value.trim(),
  };

  String get lorebookJson => groupLore.isEmpty ? '' : jsonEncode(Lorebook(entries: groupLore).toJson());

  static String _text(Object? v) => v is String ? v.trim() : '';

  static Map<String, String> _stringMap(Object? v) => v is Map
      ? {
          for (final e in v.entries)
            if (e.value is String) e.key.toString(): e.value as String,
        }
      : const {};

  static Map<String, bool> _boolMap(Object? v) => v is Map
      ? {
          for (final e in v.entries)
            if (e.value is bool) e.key.toString(): e.value as bool,
        }
      : const {};

  static List<LorebookEntry> _lore(Object? v) => [
    if (v is List)
      for (final e in v)
        if (e is Map && _text(e['content']).isNotEmpty)
          LorebookEntry(
            name: _text(e['name']),
            keys: [
              for (final k in (e['keys'] is List ? e['keys'] as List : const []))
                if (k is String && k.trim().isNotEmpty) k.trim(),
            ],
            content: _text(e['content']),
            constant: e['constant'] == true,
            enabled: e['enabled'] != false,
          ),
  ];
}
