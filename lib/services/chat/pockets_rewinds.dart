// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/item_card_journal.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/pockets_ledger.dart';

class PocketsRewinds {
  PocketsRewinds(this._messages, this._ledger, {required this.itemCards});

  final List<ChatMessage> _messages;
  final PocketsLedger _ledger;
  final ItemCardJournal Function() itemCards;

  void restoreChronologically(int start) {
    if (!_ledger.pocketsFeatureEnabled) return;
    final last = start.clamp(0, _messages.isEmpty ? 0 : _messages.length - 1);
    for (var i = 0; i <= last && i < _messages.length; i++) {
      final m = _messages[i];
      if (m.metadata?['pockets_before'] is Map) {
        restoreFromStamp(m, after: true);
      }
    }
  }

  void restoreFromStamp(ChatMessage msg, {required bool after}) {
    if (!after) {
      unawaited(itemCards().replant(msg, key: 'item_cards_retired'));
    }
    if (!_ledger.pocketsFeatureEnabled) return;
    final before = msg.metadata?['pockets_before'];
    if (before is! Map) return;
    final chId = before['char'];
    if (chId is! String || chId.isEmpty) return;
    Object? recordJson = before['record'];
    if (after) {
      final a = msg.activeMetadata?['pockets_after'];
      if (a is Map) recordJson = a;
    }
    if (_ledger.pocketsWriteAllowed(chId)) {
      _ledger.setPocketsFor(chId, Pockets.fromJson(recordJson));
    }

    final othersBefore = before['others'];
    if (othersBefore is! List) return;
    Map<String, Object?> afterByChar = {};
    if (after) {
      final ao = msg.activeMetadata?['pockets_after_others'];
      if (ao is List) {
        for (final e in ao) {
          if (e is Map && e['char'] is String) {
            afterByChar[e['char'] as String] = e['record'];
          }
        }
      }
    }
    for (final o in othersBefore) {
      if (o is! Map) continue;
      final oid = o['char'];
      if (oid is! String || oid.isEmpty) continue;
      Object? oRec = o['record'];
      if (after && afterByChar.containsKey(oid)) {
        oRec = afterByChar[oid];
      }
      if (_ledger.pocketsWriteAllowed(oid)) {
        _ledger.setPocketsFor(oid, Pockets.fromJson(oRec));
      }
    }
  }
}
