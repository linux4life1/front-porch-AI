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

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character/front_porch_extensions.dart';
import 'package:front_porch_ai/models/group_member.dart';
import 'package:front_porch_ai/services/chat/group_lite.dart' show encodeMemberFrontPorch;
import 'package:front_porch_ai/services/group_member_start.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:front_porch_ai/utils/group_realism_blobs.dart';

FrontPorchExtensions memberCopyFromGroupSeed(
  FrontPorchExtensions? ext,
  String definitionJson,
  String mid, {
  String? originId,
  String? legacyId,
}) {
  final base = ext ?? FrontPorchExtensions();
  final seeds = parseGroupRealismSeeds(definitionJson);
  final seed =
      seeds[mid] ??
      (originId == null ? null : seeds[originId]) ??
      (legacyId == null ? null : seeds[legacyId]) ??
      (seeds.isEmpty ? null : defaultGroupMemberRealismSeed());
  var out = base.copyWith(realismEnabled: seed != null);
  if (!groupAfterglowIn(definitionJson)) {
    out = out.copyWith(afterglowEnabled: false);
  }
  if (!groupPocketsIn(definitionJson)) {
    out = out.copyWith(pocketsEnabled: false);
  }
  if (seed == null) return out;
  final start = groupMemberStartOfSeed(seed);
  final bars = seed['needs'];
  int? bar(String need) {
    final key = 'needsBaseline${need[0].toUpperCase()}${need.substring(1)}';
    final v = (bars is Map ? bars[need] : null) ?? seed[key];
    return v is num ? v.toInt().clamp(0, 100) : null;
  }

  final needs = seed['needs'];
  return out.copyWith(
    shortTermBond: start.shortTerm,
    longTermBond: start.longTerm,
    trustLevel: start.trust,
    characterEmotion: start.emotion,
    emotionIntensity: start.emotionIntensity,
    needsSimEnabled: needs is Map && needs.isNotEmpty,
    needsBaselineHunger: bar('hunger'),
    needsBaselineBladder: bar('bladder'),
    needsBaselineEnergy: bar('energy'),
    needsBaselineSocial: bar('social'),
    needsBaselineFun: bar('fun'),
    needsBaselineHygiene: bar('hygiene'),
    needsBaselineComfort: bar('comfort'),
    enjoysLowHygiene: seed['enjoysLowHygiene'] is bool ? seed['enjoysLowHygiene'] as bool : null,
    needsPace: seed['needsPace'] is String ? seed['needsPace'] as String : null,
    needsOff: seed['needsOff'] is List ? [for (final n in seed['needsOff'] as List) '$n'] : null,
  );
}

Future<void> moveGroupSeedsOntoMembers(AppDatabase db, String groupId, String definitionJson) async {
  for (final row in await db.getGroupMembers(groupId)) {
    FrontPorchExtensions? ext;
    final raw = row.frontPorchExtensions;
    if (raw != null && raw.isNotEmpty) {
      try {
        ext = FrontPorchExtensions.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        continue; // Unreadable extensions stay as they are.
      }
    }
    final next = memberCopyFromGroupSeed(
      ext,
      definitionJson,
      row.id,
      originId: GroupMember.fromRow(row).originStableId,
      legacyId: stableGroupIdFrom(row.avatarFilename, row.name),
    );
    await db.updateGroupMember(
      GroupMembersCompanion(id: Value(row.id), frontPorchExtensions: Value(encodeMemberFrontPorch(next))),
    );
  }
}

Future<void> migrateGroupSeedsToMemberCopies(AppDatabase db) async {
  try {
    for (final group in await db.getAllGroups()) {
      await moveGroupSeedsOntoMembers(db, group.id, group.defaultMemberRealismState);
    }
  } catch (e) {
    debugPrint('[DB] v67: group seeds were not moved onto members: $e');
  }
}
