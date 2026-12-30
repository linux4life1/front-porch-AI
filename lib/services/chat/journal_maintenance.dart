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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'journal_ops.dart';
import 'journal_physics.dart';
import 'journal_prompt.dart';
import 'journal_review.dart';
import 'journal_store.dart';
import 'pass_support.dart';
import 'doors/turn/pov_pass.dart';
import 'tool_eval_spec.dart';
import 'journal_maintenance/journal_exchange.dart';

class JournalMaintenance {
  final JournalStore store;

  final JournalReview review;

  final ToolTransportProbe probe;

  final Future<String?> Function(String prompt) fireLLMEval;

  final Object fireToolEval;
  final bool Function() getPreferTextEvals;

  final int Function() getPassEpoch;

  final String Function(String) stripThinkBlocks;

  final String? Function() getSessionId;
  final CharacterCard? Function() getActiveCharacter;
  final GroupChat? Function() getActiveGroup;
  final List<CharacterCard> Function() getGroupCharacters;
  final String Function(CharacterCard) getCharacterIdFromCard;
  final List<ChatMessage> Function() getMessages;
  final String Function() getUserName;
  final SpeakerHistory? Function(CharacterCard owner)? getSpeakerHistory;

  final int Function() getCursor;
  final void Function(int) setCursor;

  final String Function() getRecap;
  final void Function(String) setRecap;

  final bool Function() getIsPassRunning;
  final void Function(bool) setIsPassRunning;

  final bool Function() getReviewFirst;

  final String Function() getBackendIdentity;

  final int Function() getMaxCards;
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;

  final int Function() getCurrentStoryDay;
  final String Function() getCurrentStoryClockIso;

  JournalMaintenance({
    required this.store,
    required this.review,
    required this.probe,
    required this.fireLLMEval,
    required this.fireToolEval,
    this.getPreferTextEvals = preferTextEvalsOff,
    this.getPassEpoch = passEpochNeverStale,
    required this.stripThinkBlocks,
    required this.getSessionId,
    required this.getActiveCharacter,
    required this.getActiveGroup,
    required this.getGroupCharacters,
    required this.getCharacterIdFromCard,
    required this.getMessages,
    required this.getUserName,
    this.getSpeakerHistory,
    required this.getCursor,
    required this.setCursor,
    required this.getRecap,
    required this.setRecap,
    required this.getIsPassRunning,
    required this.setIsPassRunning,
    required this.getReviewFirst,
    required this.getBackendIdentity,
    required this.getMaxCards,
    required this.onNotify,
    required this.onSaveChat,
    required this.getCurrentStoryDay,
    required this.getCurrentStoryClockIso,
  });

  late final JournalExchange _exchange = JournalExchange(
    probe: probe,
    fireLLMEval: fireLLMEval,
    fireToolEval: fireToolEval,
    getPreferTextEvals: getPreferTextEvals,
    getPassEpoch: getPassEpoch,
    stripThinkBlocks: stripThinkBlocks,
    getBackendIdentity: getBackendIdentity,
    getUserName: getUserName,
    getRecap: getRecap,
  );

  static const int kForceWindowFallback = 10;

  bool eventKickPending = false;

  Future<void> runMaintenancePass({bool force = false}) async {
    final sessionToken = getSessionId();
    if (sessionToken == null) return;
    if (getIsPassRunning()) return;
    if (!force && review.hasPendingFor(sessionToken)) return;
    eventKickPending = false;
    final epoch = getPassEpoch();
    setIsPassRunning(true);
    onNotify();

    try {
      final messages = getMessages();
      var start = getCursor().clamp(0, messages.length);
      if (messages.length - start > JournalPhysics.kFirstPassCap) {
        start = messages.length - JournalPhysics.kFirstPassCap;
      }
      if (start >= messages.length) {
        if (!force) return;
        start = (messages.length - kForceWindowFallback).clamp(0, messages.length);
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
      );
      if (owners.isEmpty) return;

      final reviewMode = getReviewFirst();
      final parked = <JournalOwnerProposals>[];
      String? parkedRecap;
      var anySucceeded = false;
      var retry = false;

      var recapOwed = true;

      for (final owner in owners) {
        final ownerId = getCharacterIdFromCard(owner);
        if (ownerId.isEmpty) continue;

        final history = getSpeakerHistory?.call(owner);
        if (getPassEpoch() != epoch || (scoped && getSessionId() != sessionToken) ||
            scoped != (history != null)) {
          return;
        }
        final saved = history?.checkpoint('journal')?['end'];
        final start = !force && saved is int && saved > sharedStart
            ? saved : sharedStart;
        if (start >= cursorTarget) continue;
        final window = messages.sublist(start, cursorTarget);
        final pass = history == null ? null : PovPass(history, 'journal', start,
            cursorTarget, () => getPassEpoch() == epoch &&
                getSessionId() == sessionToken ? getSpeakerHistory?.call(owner) : null);
        if (pass != null && pass.proof.isEmpty) continue;
        final cards = (await store.cardsFor(sessionToken, ownerId))
            .where((c) => history == null || history.citationsVisible(c.sourceMessageIds, c.metadata)).toList();
        // A shared recap may contain another character's private knowledge.
        // A POV pass stores its recap only with its owner.
        final wantsRecap = recapOwed && history == null;
        final exchange = await _exchange.run(owner: owner, cards: cards, window: window, windowStart: start, includeRecap: wantsRecap || pass != null, startedEpoch: epoch, speakerHistory: history);
        if (getPassEpoch() != epoch || (scoped && getSessionId() != sessionToken) ||
            pass?.valid == false) {
          return;
        }
        if (exchange == null) {
          if (pass != null) retry = true;
          debugPrint('[Journal] ✗ ${owner.name}: empty eval response');
          continue;
        }
        final (ops, recapText) = exchange;
        if (pass != null) pass.recap = recapText;
        final isRecapOwner = wantsRecap;
        if (wantsRecap) recapOwed = false;

        await store.coolCards(sessionToken, ownerId);

        final ownerProposals = JournalOwnerProposals(
          pass: pass,
          ownerId: ownerId,
          ownerName: owner.name,
          ops: resolveJournalOps(
            clampJournalAdds(ops, kJournalMaxNewMemories * 2),
            cards,
            window,
            start,
            getCurrentStoryDay: getCurrentStoryDay,
            getCurrentStoryClockIso: getCurrentStoryClockIso,
            speakerHistory: history,
          ),
        );

        if (reviewMode) {
          if (ownerProposals.ops.isNotEmpty || pass?.recap != null) {
            parked.add(ownerProposals);
          }
          if (isRecapOwner) parkedRecap = recapText;
        } else {
          await review.applyOwnerProposals(sessionToken, ownerProposals);
          if (isRecapOwner && recapText != null && recapText.isNotEmpty) {
            await store.persistRecap(sessionToken, recapText);
            if (getSessionId() == sessionToken) setRecap(recapText);
          } else if (isRecapOwner && recapText == null && ownerProposals.ops.isNotEmpty) {
            debugPrint(
              '[Journal] ⚠ ${owner.name}: pass produced ops but NO recap — '
              'the model skipped the recap-first instruction (or truncation '
              'was total); "Where we are" stays stale this pass.',
            );
          }
        }
        if (!reviewMode) pass?.finish();
        anySucceeded = true;
        debugPrint(
          '[Journal] ✓ ${owner.name}: ${ownerProposals.ops.length} op(s)'
          '${isRecapOwner && recapText != null ? ' + recap' : ''}'
          '${reviewMode ? ' (for review)' : ''}',
        );
      }

      if (retry) return;
      if (anySucceeded) {
        final parking = reviewMode && (parked.isNotEmpty || parkedRecap != null);
        if (parking) {
          if (getSessionId() == sessionToken) {
            review.park(JournalReviewBatch(sessionId: sessionToken, cursorTarget: cursorTarget, owners: parked, recap: parkedRecap));
          }
        } else {
          await store.persistCursor(sessionToken, cursorTarget);
          if (getSessionId() == sessionToken) {
            setCursor(cursorTarget);
            await onSaveChat();
          }
        }
      }
    } catch (e) {
      debugPrint('[Journal] Maintenance pass failed: $e');
    } finally {
      setIsPassRunning(false);
      onNotify();
    }
  }
}
