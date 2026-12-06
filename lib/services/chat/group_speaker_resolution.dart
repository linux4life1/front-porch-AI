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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/utils/character_id.dart';

CharacterCard? resolveGroupSpeakerForMessage(List<CharacterCard> cast, ChatMessage msg, {bool logOnMiss = true}) {
  if (cast.isEmpty) return null;

  final stampedId = msg.characterId;
  if (stampedId != null && stampedId.isNotEmpty) {
    for (final c in cast) {
      if (groupMemberStoreId(c) == stampedId || c.stableGroupId == stampedId) {
        return c;
      }
    }
  }

  final byName = cast.where((c) => c.name == msg.sender).toList();
  if (byName.length == 1) return byName.first;

  if (logOnMiss) {
    debugPrint(
      '[Realism:Reprocess] Could not identify who said "${msg.sender}" — '
      'skipping rather than writing their realism onto another member.',
    );
  }
  return null;
}

String? ttsVoiceForMessage(ChatMessage msg, {required List<CharacterCard>? groupCast, CharacterCard? host, List<CharacterCard> sceneGuests = const []}) {
  if (groupCast == null) {
    if (sceneGuests.isEmpty) return host?.ttsVoice;
    final cast = [?host, ...sceneGuests];
    return (resolveGroupSpeakerForMessage(cast, msg, logOnMiss: false) ?? host)?.ttsVoice;
  }
  return resolveGroupSpeakerForMessage(groupCast, msg, logOnMiss: false)?.ttsVoice;
}

CharacterCard? zonosSpeakerForMessage(
  ChatMessage msg, {
  required List<CharacterCard>? groupCast,
  CharacterCard? host,
  List<CharacterCard> sceneGuests = const [],
}) {
  if (msg.isUser || msg.isStatusBanner || msg.isDirectorNarration || msg.metadata?[kTranscriptOnlySpeakerMeta] == true || msg.characterId == '__director__') {
    return null;
  }
  final cast = groupCast ?? [?host, ...sceneGuests];
  final stamp = msg.characterId;
  if (stamp != null && stamp.isNotEmpty) {
    final privateMatches = cast.where((c) => groupMemberStoreId(c) == stamp).toList();
    if (privateMatches.isNotEmpty) return privateMatches.length == 1 ? privateMatches.single : null;
    final stableMatches = cast.where((c) => c.stableGroupId == stamp).toList();
    return stableMatches.length == 1 ? stableMatches.single : null;
  }
  final matches = cast.where((c) => c.name == msg.sender).toList();
  return matches.length == 1 ? matches.single : null;
}
