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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/utils/utils.dart';

class MemberOriginResolver {
  const MemberOriginResolver._();

  static CharacterCard? resolve({
    required String? stampedOriginStableId,
    required String memberName,
    required Iterable<CharacterCard> libraryCharacters,
  }) {
    final stamped = stampedOriginStableId?.trim();
    if (stamped != null && stamped.isNotEmpty) {
      for (final c in libraryCharacters) {
        if (c.stableGroupId == stamped) return c;
      }
    }

    final target = memberName.trim().toLowerCase();
    if (target.isEmpty) return null;
    CharacterCard? match;
    for (final c in libraryCharacters) {
      if (c.name.trim().toLowerCase() == target) {
        if (match != null) return null; // ambiguous → unresolvable
        match = c;
      }
    }
    return match;
  }

  static CharacterCard? resolveForCard(CharacterCard member, Iterable<CharacterCard> libraryCharacters) {
    final originDb = member.originLibraryDbId;
    if (originDb != null && originDb.isNotEmpty) {
      for (final c in libraryCharacters) {
        if (c.dbId == originDb) return c;
      }
    }
    final originStable = member.originStableId;
    if (originStable != null && originStable.isNotEmpty) {
      return resolve(
        stampedOriginStableId: originStable,
        memberName: member.name,
        libraryCharacters: libraryCharacters,
      );
    }
    final dbId = member.dbId;
    if (dbId != null && dbId.isNotEmpty) {
      for (final c in libraryCharacters) {
        if (c.dbId == dbId) return c;
      }
    }
    return resolve(
      stampedOriginStableId: member.stableGroupId,
      memberName: member.name,
      libraryCharacters: libraryCharacters,
    );
  }

  static ({String? sourceId, String? libraryDbId}) libraryRagIdentity({
    required String? originStableId,
    required String? originLibraryDbId,
    required String memberName,
    required Iterable<CharacterCard> libraryCharacters,
  }) {
    final stamped = originStableId?.trim();
    final stampedDb = originLibraryDbId?.trim();
    final resolved = resolve(
      stampedOriginStableId: originStableId,
      memberName: memberName,
      libraryCharacters: libraryCharacters,
    );
    return (
      sourceId: (stamped != null && stamped.isNotEmpty) ? stamped : resolved?.stableGroupId,
      libraryDbId: (stampedDb != null && stampedDb.isNotEmpty) ? stampedDb : resolved?.dbId,
    );
  }
}
