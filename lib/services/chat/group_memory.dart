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
import 'package:front_porch_ai/services/chat/member_origin_resolver.dart';
import 'package:front_porch_ai/utils/utils.dart';

const String kMemoryPresentMeta = 'memory_present';

/// Development-only experiment; normal releases retain the existing path.
const groupPresenceContextPoc = bool.fromEnvironment(
  'GROUP_PRESENCE_CONTEXT_POC',
);
const String kGroupAudienceMeta = 'group_audience';

String memoryKeyFor(CharacterCard card, Iterable<CharacterCard> library) {
  final ident = MemberOriginResolver.libraryRagIdentity(
    originStableId: card.originStableId,
    originLibraryDbId: card.originLibraryDbId,
    memberName: card.name,
    libraryCharacters: library,
  );
  final sid = ident.sourceId;
  return (sid != null && sid.isNotEmpty) ? sid : groupMemberStoreId(card);
}

List<String> legacyGroupMemoryBuckets(String groupId) => ['group_$groupId'];

Map<String, List<bool>> presentLineMasks(
  List<ChatMessage> messages,
  Iterable<String> rosterKeys,
) {
  final roster = rosterKeys.toSet();
  final masks = {
    for (final k in roster) k: List<bool>.filled(messages.length, false),
  };
  Set<String>? last;
  for (var i = 0; i < messages.length; i++) {
    final stamp = messages[i].activeMetadata?[kMemoryPresentMeta];
    if (stamp is List) {
      last = {for (final e in stamp) e.toString()};
    }
    final seen = last ?? roster;
    for (final k in roster) {
      masks[k]![i] = seen.contains(k);
    }
  }
  return masks;
}

String memoryIdFor(
  CharacterCard card,
  Iterable<CharacterCard> library, {
  required bool inGroup,
}) => inGroup ? memoryKeyFor(card, library) : card.stableGroupId;

String? memoryLibraryDbIdFor(
  CharacterCard card,
  Iterable<CharacterCard> library, {
  required bool inGroup,
}) {
  if (!inGroup) return card.dbId;
  return MemberOriginResolver.libraryRagIdentity(
    originStableId: card.originStableId,
    originLibraryDbId: card.originLibraryDbId,
    memberName: card.name,
    libraryCharacters: library,
  ).libraryDbId;
}
