// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/item_card_journal.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/pockets_eval.dart';
import 'package:front_porch_ai/services/chat/pockets_ledger.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/storage/settings/memory_settings.dart';

class PocketsPass {
  PocketsPass(
    this._scope,
    this._ledger,
    this._eval, {
    required this.fusedReply,
    required this.itemCards,
    required this.currentSessionId,
    required this.storyDayCount,
    required this.memorySettings,
  });

  final RealismScope _scope;
  final PocketsLedger _ledger;
  final PocketsEval _eval;

  final String? Function() fusedReply;
  final ItemCardJournal Function() itemCards;
  final String? Function() currentSessionId;
  final int Function() storyDayCount;
  final MemorySettings Function() memorySettings;

  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  List<CharacterCard> get _groupCharacters => _scope.session.groupCharacters;
  List<ChatMessage> get _messages => _scope.session.messages;
  String? get _currentSessionId => currentSessionId();
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);

  Future<void> run(String reply, {bool asContinuation = false}) async {
    if (reply.trim().isEmpty) return;

    final speaker = _activeCharacter;
    if (speaker == null) return;
    final charId = _getCharacterIdFromCard(speaker);
    if (!_ledger.pocketsEnabledFor(charId)) return;

    final record = _ledger.pocketsFor(charId) ?? PocketsLedger.startingPocketsFor(speaker);
    final day = storyDayCount();
    record.expireSetAside(day);

    final beforeJson = record.toJson();

    final others = _ledger.pocketTransferRoster(charId);
    final transfersOn = others.isNotEmpty;

    final handedOver = <(String, PocketItem)>[];
    final onTransfer = transfersOn
        ? (String to, PocketItem item) {
            final match = resolveRecipient(to, others);
            if (match != null) handedOver.add((match, item));
          }
        : null;

    final fused = fusedReply();
    final events = <PocketEvent>[];
    final List<String> receipts;
    if (fused != null) {
      final ops = PocketsEval.parseOps(fused);
      receipts = ops.isEmpty ? const [] : applyPocketOps(record, ops, onTransfer: onTransfer, day: day, events: events);
    } else {
      receipts = await _eval.evaluateAndApply(
        charName: speaker.name,
        pockets: record,
        reply: clampEvalMessage(reply),
        recentExchange: recentExchange(_messages),
        others: others,
        onTransfer: onTransfer,
        day: day,
        events: events,
      );
    }

    final othersBefore = <Map<String, dynamic>>[];
    final othersAfter = <Map<String, dynamic>>[];
    final seenRecipients = <String>{};
    for (final (to, item) in handedOver) {
      final matches = _groupCharacters.where((c) => c.name == to);
      if (matches.isEmpty) continue;
      final recipient = matches.first;
      final rid = _getCharacterIdFromCard(recipient);
      if (!_ledger.pocketsWriteAllowed(rid)) continue;
      final theirs = _ledger.pocketsFor(rid) ?? PocketsLedger.startingPocketsFor(recipient);
      if (seenRecipients.add(rid)) {
        othersBefore.add({'char': rid, 'record': theirs.toJson()});
      }
      theirs.carrying.add(item);
      while (theirs.carrying.length > kMaxCarrying) {
        theirs.carrying.removeAt(0);
      }
      _ledger.setPocketsFor(rid, theirs);
      debugPrint('[Pockets] ${speaker.name} -> ${recipient.name}: ${item.display}');
    }
    for (final ob in othersBefore) {
      final rid = ob['char'] as String;
      final afterRec = _ledger.pocketsFor(rid);
      if (afterRec != null) {
        othersAfter.add({'char': rid, 'record': afterRec.toJson()});
      }
    }

    _ledger.setPocketsFor(charId, record);

    if (events.isNotEmpty && memorySettings().journalEnabled && _currentSessionId != null) {
      try {
        await itemCards().write(charId, events, asContinuation: asContinuation);
      } catch (e) {
        debugPrint('[Journal] item cards skipped: $e');
      }
    }

    if (receipts.isEmpty && othersBefore.isEmpty) {
      _scope.notify();
      return;
    }

    final msg = _messages.isNotEmpty ? _messages.last : null;
    if (msg != null && !msg.isUser) {
      final existingBefore = msg.metadata?['pockets_before'];
      if (asContinuation && existingBefore is Map && existingBefore['char'] == charId) {
        if (othersBefore.isNotEmpty) {
          final prior = (existingBefore['others'] as List?) ?? const [];
          final priorChars = <Object?>{
            for (final o in prior)
              if (o is Map) o['char'],
          };
          msg.metadata = {
            ...?msg.metadata,
            'pockets_before': {
              ...existingBefore,
              'others': [
                ...prior,
                for (final ob in othersBefore)
                  if (!priorChars.contains(ob['char'])) ob,
              ],
            },
          };
        }
      } else {
        final beforeStamp = <String, dynamic>{'char': charId, 'record': beforeJson};
        if (othersBefore.isNotEmpty) beforeStamp['others'] = othersBefore;
        msg.metadata = {...?msg.metadata, 'pockets_before': beforeStamp};
      }
      final afterMeta = <String, dynamic>{...?msg.activeMetadata, 'pockets_after': record.toJson()};
      if (receipts.isNotEmpty) {
        final prior = asContinuation ? (msg.activeMetadata?['pocket_changes'] as List?)?.whereType<String>() : null;
        afterMeta['pocket_changes'] = [...?prior, ...receipts];
      }
      final priorAfterOthers = asContinuation ? (msg.activeMetadata?['pockets_after_others'] as List?) : null;
      if (othersAfter.isNotEmpty || (priorAfterOthers?.isNotEmpty ?? false)) {
        final newChars = <Object?>{for (final oa in othersAfter) oa['char']};
        afterMeta['pockets_after_others'] = [
          ...?priorAfterOthers?.where((o) => o is Map && !newChars.contains(o['char'])),
          ...othersAfter,
        ];
      }
      msg.activeMetadata = afterMeta;
      await _scope.saveChat();
    }
    _scope.notify();
  }
}
