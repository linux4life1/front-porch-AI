// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Group Away recovery: quiet glance pulse + at most one spoken return.
// At work is clock-driven and never enters this path. 1:1 never skips.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/presence_derive.dart';
import 'package:front_porch_ai/services/chat/scene_guest_director.dart';

const int kAwayPulseEveryPresentTurns = 3;

class AwayPulseState {
  int presentSpeakerTurns = 0;
  String? pendingReturnSpeakId;
  bool consumingReturnSpeak = false;
  bool returnSpeakUsedThisUserSend = false;
  bool pendingReturnForcedByAt = false;
  String lastUserText = '';

  void reset() {
    presentSpeakerTurns = 0;
    pendingReturnSpeakId = null;
    consumingReturnSpeak = false;
    returnSpeakUsedThisUserSend = false;
    pendingReturnForcedByAt = false;
    lastUserText = '';
  }

  void beginUserSend(String userText) {
    lastUserText = userText;
    returnSpeakUsedThisUserSend = false;
    pendingReturnSpeakId = null;
    consumingReturnSpeak = false;
    pendingReturnForcedByAt = false;
  }

  void finishTurn() {
    pendingReturnSpeakId = null;
    consumingReturnSpeak = false;
    pendingReturnForcedByAt = false;
  }
}

abstract final class AwayPulse {
  static const everyPresentTurns = kAwayPulseEveryPresentTurns;

  static bool cadenceDue(int presentSpeakerTurns) =>
      presentSpeakerTurns > 0 && presentSpeakerTurns % everyPresentTurns == 0;

  static bool shouldPulse({required bool fromUserSend, required int presentSpeakerTurns, bool nobodyPresent = false}) =>
      fromUserSend || nobodyPresent || cadenceDue(presentSpeakerTurns);

  static bool shouldWriteSkipBanner({required bool speakerSkips, required bool hasUnconsumedReturn}) =>
      speakerSkips && !hasUnconsumedReturn;

  static bool shouldInjectReturnSpeakHint({required bool forcedByAtMention}) => !forcedByAtMention;

  static String? pickReturnSpeak({
    required String? addressedAwayId,
    required List<String> flippedTrueOldestFirst,
    required bool alreadyUsedThisSend,
  }) {
    if (alreadyUsedThisSend) return null;
    if (addressedAwayId != null) return addressedAwayId;
    if (flippedTrueOldestFirst.isEmpty) return null;
    return flippedTrueOldestFirst.first;
  }

  static List<String> orderOldestAway(Iterable<({String id, int lastSpokeIndex})> flipped) {
    final list = flipped.toList()..sort((a, b) => a.lastSpokeIndex.compareTo(b.lastSpokeIndex));
    return [for (final e in list) e.id];
  }

  static CharacterCard? addressedAwayMember({
    required List<CharacterCard> roster,
    required String userText,
    required PresenceWhere Function(CharacterCard card) presenceOf,
  }) {
    final hit = SceneGuestDirector.atMentionedCard(roster, userText);
    if (hit == null) return null;
    return presenceOf(hit) == PresenceWhere.away ? hit : null;
  }

  static List<CharacterCard> quietPulseTargets({
    required List<CharacterCard> roster,
    required String userText,
    required PresenceWhere Function(CharacterCard card) presenceOf,
    bool Function(CharacterCard card)? isHeld,
  }) {
    final away = [
      for (final card in roster)
        if (presenceOf(card) == PresenceWhere.away && !(isHeld?.call(card) ?? false)) card,
    ];
    if (away.length <= 1) return away;
    final mentioned = <CharacterCard>[];
    final rest = <CharacterCard>[];
    for (final card in away) {
      if (SceneGuestDirector.isMidSentenceMention(card.name, userText) ||
          SceneGuestDirector.isVocativeAddress(card.name, userText)) {
        mentioned.add(card);
      } else {
        rest.add(card);
      }
    }
    return [...mentioned, ...rest];
  }

  static String returnSpeakHint(String charName) =>
      '[$charName was away and is rejoining the scene now. Write a short '
      'in-scene beat of coming back — one or two sentences. Stay in '
      'character. Do not recap the whole conversation.]';
}
