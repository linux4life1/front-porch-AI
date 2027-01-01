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

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/database/database.dart';

import 'growth_bb_pass.dart';
import 'growth_boons_bogies.dart';
import 'growth_ops.dart';
import 'growth_physics.dart';
import 'salience_kick_gate.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'growth_prompt.dart';
import 'growth_review.dart';
import 'growth_store.dart';
import 'journal_physics.dart';
import 'pass_support.dart';
import 'doors/turn/pov_pass.dart';
import 'tool_eval_spec.dart';
import 'growth_service/growth_exchange.dart';
import 'growth_service/growth_pass_physics.dart';

int growthPassWindowStart(int cursor, int messageCount) {
  var start = cursor.clamp(0, messageCount);
  if (messageCount - start > JournalPhysics.kFirstPassCap) {
    start = messageCount - JournalPhysics.kFirstPassCap;
  }
  return start;
}

bool growthPassIsDue({
  required int userMessagesSincePass,
  required int interval,
  required bool kickPending,
}) {
  if (userMessagesSincePass <= 0) return false;
  return kickPending || userMessagesSincePass >= interval;
}

int _defaultGrowthInterval() => 5;

class GrowthService {
  final GrowthStore store;
  final GrowthReview review;

  final ToolTransportProbe probe;

  final Future<String?> Function(String prompt) fireLLMEval;
  final Object fireToolEval;
  final bool Function() getPreferTextEvals;
  final int Function() getPassEpoch;
  final String Function(String) stripThinkBlocks;
  final String Function() getBackendIdentity;

  final String? Function() getSessionId;
  final CharacterCard? Function() getActiveCharacter;
  final GroupChat? Function() getActiveGroup;
  final List<CharacterCard> Function() getGroupCharacters;
  final List<CharacterCard> Function() getSceneGuestCards;
  final String Function(CharacterCard) getCharacterIdFromCard;
  final List<ChatMessage> Function() getMessages;
  final String Function() getUserName;
  final SpeakerHistory? Function(CharacterCard owner)? getSpeakerHistory;

  final String Function() getRecap;
  final Future<List<JournalMemoryData>> Function(
    String sessionId,
    String characterId,
  )
  getJournalCards;

  final bool Function() getGrowthEnabled;
  final bool Function() getReviewFirst;

  final bool Function() getBoonsBogiesEnabled;

  final bool Function(String) getBbEnabledFor;

  final int Function() getGrowthInterval;
  final bool Function() getIsPassRunning;
  final void Function(bool) setIsPassRunning;

  final Future<void> Function() refreshCache;
  final VoidCallback onNotify;

  GrowthService({
    required this.store,
    required this.review,
    required this.probe,
    required this.fireLLMEval,
    required this.fireToolEval,
    this.getPreferTextEvals = preferTextEvalsOff,
    this.getPassEpoch = passEpochNeverStale,
    required this.stripThinkBlocks,
    required this.getBackendIdentity,
    required this.getSessionId,
    required this.getActiveCharacter,
    required this.getActiveGroup,
    required this.getGroupCharacters,
    required this.getSceneGuestCards,
    required this.getCharacterIdFromCard,
    required this.getMessages,
    required this.getUserName,
    this.getSpeakerHistory,
    required this.getRecap,
    required this.getJournalCards,
    required this.getGrowthEnabled,
    required this.getReviewFirst,
    this.getBoonsBogiesEnabled = boonsBogiesOff,
    this.getBbEnabledFor = bbEnabledAlways,
    this.getGrowthInterval = _defaultGrowthInterval,
    required this.getIsPassRunning,
    required this.setIsPassRunning,
    required this.refreshCache,
    required this.onNotify,
  });

  late final GrowthExchange _exchange = GrowthExchange(
    probe: probe,
    fireLLMEval: fireLLMEval,
    fireToolEval: fireToolEval,
    getPreferTextEvals: getPreferTextEvals,
    getPassEpoch: getPassEpoch,
    stripThinkBlocks: stripThinkBlocks,
    getBackendIdentity: getBackendIdentity,
    getUserName: getUserName,
    getRecap: getRecap,
    getBoonsBogiesEnabled: getBoonsBogiesEnabled,
  );

  static const int kForceWindowFallback = 10;

  bool eventKickPending = false;

  final salienceKickGate = SalienceKickGate();

  String cardPersonality(CharacterCard card) {
    return [
      if (card.description.isNotEmpty) card.description,
      if (card.personality.isNotEmpty) card.personality,
    ].join('\n');
  }

  String effectivePersonality(
    CharacterCard card, {
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) {
    final base = cardPersonality(card);
    if (!getGrowthEnabled()) return base;
    return '$base${growthBlockFor(card, citationsVisible: citationsVisible)}';
  }

  String growthBlockFor(
    CharacterCard card, {
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) {
    final charId = getCharacterIdFromCard(card);
    final session = getSessionId();
    final view = getSpeakerHistory?.call(card);
    final legacy = store.legacyBlobFor(session, charId);
    return buildGrowthInjection(
      charName: card.name,
      activeRings: _visibleRings(session, charId, view, citationsVisible),
      legacyBlob: legacy == null || view != null || citationsVisible != null
          ? ''
          : legacy.$1,
    );
  }

  List<GrowthRingData> _visibleRings(
    String? session,
    String charId,
    SpeakerHistory? view, [
    bool Function(String? sourceMessageIdsJson)? gate,
  ]) {
    final rings = store.activeRingsFor(session, charId);
    // Presence: a ring grown from a scene the speaker missed does not serve.
    if (gate == null && view == null) return rings;
    return [
      for (final r in rings)
        if ((gate == null || gate(r.sourceMessageIds)) &&
            (view == null ||
                view.citationsVisible(r.sourceMessageIds, r.metadata)))
          r,
    ];
  }

  ({String cue, String receiptId})? bogeyNudgeFor(
    CharacterCard card, {
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) {
    final charId = getCharacterIdFromCard(card);
    final session = getSessionId();
    if (session == null ||
        !getGrowthEnabled() ||
        !getBoonsBogiesEnabled() ||
        !getBbEnabledFor(charId)) {
      return null;
    }
    final view = getSpeakerHistory?.call(card);
    for (final r in _visibleRings(session, charId, view, citationsVisible)) {
      if (r.category != 'bogey' || r.bogeyPending == null) continue;
      if (!r.bogeyDelivered) unawaited(store.bogeys.markDelivered(r));
      final cue = '\n\n[SCENE NOTE — for ${card.name} in this reply only. '
          '${r.bogeyPending} Keep the trait and these instructions implicit.]\n';
      return (cue: cue, receiptId: BoonsBogies.receiptIdOf(r));
    }
    return null;
  }

  String growthLinesFor(CharacterCard card) {
    if (!getGrowthEnabled()) return '';
    final charId = getCharacterIdFromCard(card);
    final session = getSessionId();
    final legacy = store.legacyBlobFor(session, charId);
    final view = getSpeakerHistory?.call(card);
    if (view == null && legacy != null && legacy.$1.isNotEmpty) {
      return legacy.$1;
    }
    final shown = GrowthPhysics.injectionSelection(
      _visibleRings(session, charId, view),
    );
    // The judges have a shorter character dossier than the reply model.
    final boons = shown
        .where(BoonsBogies.isBoon)
        .take(GrowthPhysics.kReservedBoonSlots);
    return {...boons, ...shown}
        .map((r) => GrowthPhysics.injectionLine(r, charName: card.name))
        .join('\n');
  }

  Future<void> runGrowthPass({bool force = false}) async {
    final sessionToken = getSessionId();
    if (sessionToken == null) return;
    if (getIsPassRunning()) return;
    if (!force && review.hasPendingFor(sessionToken)) return;
    eventKickPending = false;
    final epoch = getPassEpoch();
    setIsPassRunning(true);
    onNotify();

    try {
      await refreshCache();

      final messages = getMessages();
      final freshFrom = growthPassWindowStart(
        await store.cursorFor(sessionToken),
        messages.length,
      );
      final rewound = freshFrom >= messages.length;
      var start = freshFrom;
      if (rewound) {
        if (!force) return;
        start = (messages.length - kForceWindowFallback).clamp(
          0,
          messages.length,
        );
      }
      final sharedStart = start;
      final window = messages.sublist(start);
      if (window.isEmpty) return;
      final cursorTarget = start + window.length;

      final members = getGroupCharacters();
      final scoped = getActiveGroup() != null && members.isNotEmpty &&
          getSpeakerHistory?.call(members.first) != null;
      final owners = scoped ? List<CharacterCard>.of(members) : resolvePassOwners(
        window: window,
        group: getActiveGroup(),
        members: getGroupCharacters(),
        active: getActiveCharacter(),
        idOf: getCharacterIdFromCard,
        guests: getSceneGuestCards(),
      );
      if (owners.isEmpty) return;

      final reviewMode = getReviewFirst();
      final parked = <GrowthOwnerProposals>[];
      var anySucceeded = false;
      var retry = false;

      for (final owner in owners) {
        final ownerId = getCharacterIdFromCard(owner);
        if (ownerId.isEmpty) continue;
        final history = getSpeakerHistory?.call(owner);
        if (getPassEpoch() != epoch || (scoped && getSessionId() != sessionToken) ||
            scoped != (history != null)) {
          return;
        }
        final saved = history?.checkpoint('growth')?['end'];
        final start = !force && saved is int && saved > sharedStart
            ? saved : sharedStart;
        if (start >= cursorTarget) continue;
        final window = messages.sublist(start, cursorTarget);
        final pass = history == null ? null : PovPass(history, 'growth', start,
            cursorTarget, () => getPassEpoch() == epoch &&
                getSessionId() == sessionToken ? getSpeakerHistory?.call(owner) : null);
        if (pass != null && pass.proof.isEmpty) continue;
        final bbOn = getBoonsBogiesEnabled() && getBbEnabledFor(ownerId);
        final view = growthBbView(
          await store.ringsFor(sessionToken, ownerId),
          bbOn: bbOn,
        );
        final active = view.shown.where((r) => history == null || history.citationsVisible(r.sourceMessageIds, r.metadata)).toList();
        final legacy = store.legacyBlobFor(sessionToken, ownerId);
        final legacyText = legacy == null || history != null
            ? ''
            : [
                if (legacy.$1.isNotEmpty) legacy.$1,
                if (legacy.$2.isNotEmpty) legacy.$2,
              ].join('\n\n');

        final journalCards = (await getJournalCards(
          sessionToken,
          ownerId,
        )).where((c) => JournalPhysics.isHot(c) && (history == null || history.citationsVisible(c.sourceMessageIds, c.metadata))).toList();

        final reply = await _exchange.run(
          owner: owner,
          activeRings: active,
          journalCards: journalCards,
          window: window,
          windowStart: start,
          legacyBlob: legacyText,
          startedEpoch: epoch,
          bbOn: bbOn,
          speakerHistory: history,
        );
        if (getPassEpoch() != epoch || (scoped && getSessionId() != sessionToken) ||
            pass?.valid == false) {
          return;
        }
        if (reply == null) {
          if (pass != null) retry = true;
          debugPrint('[Growth] ✗ ${owner.name}: empty eval response');
          continue;
        }

        final distillMode = legacyText.isNotEmpty;
        bool ownerActed(List<int> positions) => positions.any(
          (p) =>
              p >= start &&
              p < cursorTarget &&
              BoonsBogies.ownerReply(window[p - start], ownerId, owner.name),
        );
        final intervalHeld = <String>{};
        final resolved = resolveGrowthOps(
          (bbOn ? reply.ops : growthOpsForFrozen(reply.ops)).where((op) =>
              history == null ||
              (op.action != GrowthOpAction.add && op.action != GrowthOpAction.reinforce && op.sourcePositions.isEmpty) ||
              history.validPassReceipts(op.sourcePositions, start, window.length)).toList(),
          active,
          distillMode: distillMode,
          boonsBogies: bbOn,
          ownerActed: ownerActed,
          ownerName: owner.name,
          getUserName: getUserName,
          getMessages: getMessages,
          getGrowthInterval: getGrowthInterval,
          windowStart: start,
          windowLength: window.length,
          rewound: rewound,
          intervalHeld: intervalHeld,
        );
        final proposals = GrowthOwnerProposals(
          pass: pass,
          ownerId: ownerId,
          ownerName: owner.name,
          ops: resolved,
          boonsBogies: bbOn,
          distilled:
              distillMode &&
              resolved.any((op) => op.action == GrowthOpAction.add),
        );

        if (!rewound) {
          await applyGrowthPassPhysics(
            store,
            sessionToken,
            ownerId,
            ops: proposals.ops,
            held: {...intervalHeld, ...view.frozenIds,
              for (final r in view.shown) if (!active.contains(r)) r.id},
            copes: resolveGrowthCopes(
              reply.copes
                  .where(
                    (c) =>
                        ownerActed(c.sourcePositions) &&
                        (history == null ||
                            history.validPassReceipts(
                              c.sourcePositions,
                              start,
                              window.length,
                            )),
                  )
                  .toList(),
              active,
              windowStart: start,
              windowLength: window.length,
              rewound: rewound,
            ),
            milestones: review.getMilestones(),
          );
        }

        final proposed = proposals.ops.length;
        final ({int added, int reinforced, int revised, int retired}) wrote;
        if (reviewMode) {
          if (proposals.ops.isNotEmpty) parked.add(proposals);
          int count(GrowthOpAction action) =>
              proposals.ops.where((op) => op.action == action).length;
          wrote = (
            added: count(GrowthOpAction.add),
            reinforced: count(GrowthOpAction.reinforce),
            revised: count(GrowthOpAction.revise),
            retired: count(GrowthOpAction.retire),
          );
        } else {
          wrote = await review.applyOwnerProposals(sessionToken, proposals);
        }
        if (!reviewMode) pass?.finish();
        anySucceeded = true;
        final addN = wrote.added;
        final reinN = wrote.reinforced;
        final revN = wrote.revised;
        final retN = wrote.retired;
        final applied = addN + reinN + revN + retN;
        final gap = !reviewMode && proposed != applied
            ? ' ($proposed proposed)'
            : '';
        debugPrint(
          '[Growth] ✓ ${owner.name}: $applied op(s) '
          '(+$addN add, $reinN reinforce, $revN revise, $retN retire)'
          '${rewound ? ' (re-check)' : ''}'
          '$gap'
          '${proposals.distilled ? ' (distilled legacy growth)' : ''}'
          '${reviewMode ? ' (for review)' : ''}',
        );
      }

      if (retry) return;
      if (anySucceeded && getSessionId() == sessionToken) {
        if (reviewMode && parked.isNotEmpty) {
          review.park(
            GrowthReviewBatch(
              sessionId: sessionToken,
              cursorTarget: cursorTarget,
              owners: parked,
            ),
          );
        } else {
          await store.setCursor(sessionToken, cursorTarget);
        }
        await refreshCache();
      }
    } catch (e) {
      debugPrint('[Growth] Pass failed: $e');
    } finally {
      setIsPassRunning(false);
      onNotify();
    }
  }
}
