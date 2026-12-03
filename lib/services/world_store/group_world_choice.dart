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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/group_chat.dart';
import 'package:front_porch_ai/models/world.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class GroupWorldChoice {
  const GroupWorldChoice({this.settingId, this.loreIds = const []});

  final String? settingId;
  final List<String> loreIds;

  ({List<String> worldIds, List<String> loreWorldIds}) get fields => (
    worldIds: [?settingId],
    loreWorldIds: [
      for (final id in loreIds)
        if (id != settingId) id,
    ],
  );

  @override
  bool operator ==(Object other) {
    if (other is! GroupWorldChoice || other.settingId != settingId || other.loreIds.length != loreIds.length) {
      return false;
    }
    for (var i = 0; i < loreIds.length; i++) {
      if (other.loreIds[i] != loreIds[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(settingId, Object.hashAll(loreIds));
}

GroupWorldChoice groupWorldChoiceOf(
  GroupChat group, {
  required World? Function(String idOrName) resolve,
  required World? Function(String id) lookup,
  required World? Function(String id) climateAuthorFor,
}) => worldChoiceOfRefs(
  worldRefs: group.worldIds,
  loreRefs: group.loreWorldIds,
  resolve: resolve,
  lookup: lookup,
  climateAuthorFor: climateAuthorFor,
);

GroupWorldChoice worldChoiceOfRefs({
  required List<String> worldRefs,
  required List<String>? loreRefs,
  required World? Function(String idOrName) resolve,
  required World? Function(String id) lookup,
  required World? Function(String id) climateAuthorFor,
}) {
  final lore = loreRefs;
  if (lore != null) {
    final setting = worldRefs.isEmpty ? null : resolve(worldRefs.first)?.id;
    return GroupWorldChoice(
      settingId: setting,
      loreIds: [
        for (final ref in lore)
          if (resolve(ref)?.id case final id? when id != setting) id,
      ],
    );
  }
  String? setting;
  final rest = <String>[];
  final seen = <String>{};
  for (final ref in worldRefs) {
    final w = resolve(ref);
    if (w == null) continue;
    final start = startingPlaceOf(w, lookup);
    final startsInside = topWorldOf(start, lookup).id != start.id;
    final slot = startsInside ? start.id : w.id;
    if (!seen.add(slot)) continue;
    if (setting == null && (startsInside || climateAuthorFor(slot) != null)) {
      setting = w.id;
    } else {
      rest.add(w.id);
    }
  }
  return GroupWorldChoice(settingId: setting, loreIds: rest);
}

GroupWorldChoice groupWorldChoiceIn(GroupChat group, WorldRepository repo) => groupWorldChoiceOf(
  group,
  resolve: (ref) => repo.worldById(ref) ?? repo.worldByName(ref),
  lookup: repo.worldById,
  climateAuthorFor: repo.climateAuthorFor,
);

GroupWorldChoice characterWorldChoiceIn(CharacterCard card, WorldRepository repo) => worldChoiceOfRefs(
  worldRefs: card.worldNames,
  loreRefs: card.loreWorldNames,
  resolve: (ref) => repo.worldById(ref) ?? repo.worldByName(ref),
  lookup: repo.worldById,
  climateAuthorFor: repo.climateAuthorFor,
);

GroupWorldChoice? groupWorldChoiceFromChat({
  required String? primaryId,
  required List<String> loreIds,
  required World? Function(String id) lookup,
}) {
  String? top(String id) {
    final w = lookup(id);
    return w == null ? null : topWorldOf(w, lookup).id;
  }

  final setting = primaryId == null ? null : top(primaryId);
  final lore = <String>[];
  for (final id in loreIds) {
    final t = top(id);
    if (t != null && t != setting && !lore.contains(t)) lore.add(t);
  }
  if (setting == null && lore.isEmpty) return null;
  return GroupWorldChoice(settingId: setting, loreIds: lore);
}

({List<String> worldIds, List<String>? loreWorldIds}) groupWorldFieldsToSave({
  required List<String> storedWorldIds,
  required List<String>? storedLoreWorldIds,
  required GroupWorldChoice chosen,
  required GroupWorldChoice asLoaded,
}) {
  if (chosen == asLoaded) {
    return (
      worldIds: List.of(storedWorldIds),
      loreWorldIds: storedLoreWorldIds == null ? null : List.of(storedLoreWorldIds),
    );
  }
  final f = chosen.fields;
  return (worldIds: f.worldIds, loreWorldIds: f.loreWorldIds);
}

bool groupNeedsWorldSplitNotice(GroupChat group) => group.loreWorldIds == null && group.worldIds.length > 1;

bool characterNeedsWorldSplitNotice(CharacterCard card) => card.loreWorldNames == null && card.worldNames.length > 1;
