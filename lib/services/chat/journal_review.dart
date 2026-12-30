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
import 'doors/turn/pov_pass.dart';

import 'journal_ops.dart';
import 'journal_physics.dart';
import 'journal_store.dart';

class JournalProposedOp {
  final JournalOpAction action;

  final String? cardId;

  final String? oldContent;

  final String text;
  final String category;

  final String? feeling;

  final String? emotionLabel;
  final String? emotionIntensity;

  final List<int> sourcePositions;

  bool accepted = true;

  final int? storyDay;
  final String? storyClock;

  JournalProposedOp({
    required this.action,
    this.cardId,
    this.oldContent,
    this.text = '',
    this.category = 'moment',
    this.feeling,
    this.emotionLabel,
    this.emotionIntensity,
    this.sourcePositions = const [],
    this.storyDay,
    this.storyClock,
  });
}

class JournalOwnerProposals {
  final PovPass? pass;
  bool recapAccepted = true;
  final String ownerId;
  final String ownerName;
  final List<JournalProposedOp> ops;

  JournalOwnerProposals({this.pass, required this.ownerId, required this.ownerName, required this.ops});
}

class JournalReviewBatch {
  final String sessionId;

  final int cursorTarget;
  final List<JournalOwnerProposals> owners;

  final String? recap;
  bool recapAccepted = true;

  JournalReviewBatch({required this.sessionId, required this.cursorTarget, required this.owners, this.recap});

  int get totalProposals => owners.fold(0, (n, o) => n + o.ops.length + (o.pass?.recap == null ? 0 : 1)) + (recap == null ? 0 : 1);
}

class JournalReview {
  final JournalStore store;
  final String? Function() getSessionId;
  final void Function(String) setRecap;
  final void Function(int) setCursor;
  final Future<void> Function() onSaveChat;
  final VoidCallback onNotify;
  final int Function() getMaxCards;

  JournalReview({
    required this.store,
    required this.getSessionId,
    required this.setRecap,
    required this.setCursor,
    required this.onSaveChat,
    required this.onNotify,
    required this.getMaxCards,
  });

  JournalReviewBatch? _pending;
  JournalReviewBatch? get pending => _pending;

  bool hasPendingFor(String? sessionId) => _pending != null && sessionId != null && _pending!.sessionId == sessionId;

  void park(JournalReviewBatch batch) {
    _pending = batch;
    onNotify();
  }

  Future<void> applyOwnerProposals(String sessionId, JournalOwnerProposals owner) async {
    final cards = await store.cardsFor(sessionId, owner.ownerId);
    final byId = {for (final c in cards) c.id: c};
    for (final op in owner.ops) {
      if (owner.pass?.valid == false) break;
      if (!op.accepted) continue;
      switch (op.action) {
        case JournalOpAction.add:
          await store.addCard(
            sessionId: sessionId,
            characterId: owner.ownerId,
            content: op.text,
            category: op.category,
            emotionLabel: op.emotionLabel,
            emotionIntensity: op.emotionIntensity,
            sourcePositions: op.sourcePositions,
            extraMetadata: owner.pass?.evidence(op.sourcePositions),
            storyDay: op.storyDay,
            storyClock: op.storyClock,
            maxCards: getMaxCards(),
          );
          break;
        case JournalOpAction.revise:
          final card = byId[op.cardId];
          if (card == null) continue;
          if (JournalPhysics.isPassLockedCard(card)) continue;
          final pass = owner.pass;
          final positions = pass?.revisionPositions(card.sourceMessageIds);
          await store.reviseCard(card, content: op.text, feeling: op.feeling,
              positions: positions, metadata: pass?.metadata(card.metadata, positions!));
          break;
        case JournalOpAction.retire:
          if (op.cardId == null || !byId.containsKey(op.cardId)) continue;
          final retiring = byId[op.cardId];
          if (retiring != null && JournalPhysics.isPassLockedCard(retiring)) {
            continue;
          }
          await store.retireCard(op.cardId!);
          break;
        case JournalOpAction.pin:
          if (op.cardId == null || !byId.containsKey(op.cardId)) continue;
          await store.setPinned(op.cardId!, true);
          break;
      }
    }
    await store.embedMissing(sessionId, owner.ownerId);
  }

  Future<void> apply() async {
    final batch = _pending;
    if (batch == null) return;
    if (getSessionId() != batch.sessionId) {
      _pending = null;
      onNotify();
      return;
    }
    if (batch.owners.any((o) => o.pass?.valid == false)) {
      _pending = null;
      onNotify();
      return;
    }
    for (final owner in batch.owners) {
      await applyOwnerProposals(batch.sessionId, owner);
      if (!owner.recapAccepted) owner.pass?.recap = null;
      owner.pass?.finish();
    }
    final recap = batch.recap;
    if (recap != null && recap.isNotEmpty && batch.recapAccepted) {
      await store.persistRecap(batch.sessionId, recap);
    }
    await store.persistCursor(batch.sessionId, batch.cursorTarget);
    _pending = null;
    if (getSessionId() == batch.sessionId) {
      if (recap != null && batch.recapAccepted) setRecap(recap);
      setCursor(batch.cursorTarget);
      await onSaveChat();
    }
    onNotify();
    debugPrint('[Journal] ✓ Review applied (${batch.totalProposals} proposal(s))');
  }

  Future<void> discard() async {
    final batch = _pending;
    _pending = null;
    if (batch == null) return;
    await store.persistCursor(batch.sessionId, batch.cursorTarget);
    if (getSessionId() == batch.sessionId) {
      setCursor(batch.cursorTarget);
      await onSaveChat();
    }
    onNotify();
    debugPrint('[Journal] ✗ Review discarded');
  }

  void abandon() {
    if (_pending == null) return;
    _pending = null;
    onNotify();
  }
}
