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
import 'package:front_porch_ai/services/chat/climax_eval.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine.dart';
import 'package:front_porch_ai/services/chat/pockets_ledger.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/reply_facts_eval.dart';

class ReplyFacts {
  ReplyFacts(
    this._scope,
    this._ledger, {
    required this.afterglowActive,
    required this.storyDayCount,
    required this.buildEval,
  });

  final RealismScope _scope;
  final PocketsLedger _ledger;

  final bool Function() afterglowActive;
  final int Function() storyDayCount;

  final ReplyFactsEval Function() buildEval;

  String? raw;

  Future<void> prefetch(String reply) async {
    this.raw = null;
    if (reply.trim().isEmpty) return;
    final speaker = _scope.session.activeCharacter;
    if (speaker == null) return;

    final askClimax = afterglowActive();
    final askPockets = _ledger.pocketsEnabledFor(_scope.characterIdFor(speaker));
    final askPosture = _scope.realismEnabled() && !(_scope.session.activeGroup != null && _scope.observerMode());
    final live = (askClimax ? 1 : 0) + (askPockets ? 1 : 0) + (askPosture ? 1 : 0);
    if (live < 2) return;

    final charId = _scope.characterIdFor(speaker);
    final record = askPockets ? (_ledger.pocketsFor(charId) ?? PocketsLedger.startingPocketsFor(speaker)) : null;
    record?.expireSetAside(storyDayCount());
    final others = askPockets ? _ledger.pocketTransferRoster(charId) : const <String>[];

    final emotionCtx = _scope.emotion().isNotEmpty
        ? '${speaker.name} is currently feeling ${_scope.emotion()} '
              '(${_scope.intensity()}). '
        : '';
    final postureCtx = _scope.relationship().spatialStance.isNotEmpty
        ? 'Recent position reference: ${speaker.name} was '
              '"${_scope.relationship().spatialStance}". '
        : '';

    final raw = await buildEval().fetch(
      charName: speaker.name,
      reply: clampEvalMessage(reply),
      recentExchange: recentExchange(_scope.session.messages),
      askClimax: askClimax,
      pockets: record,
      others: others,
      askPosture: askPosture,
      emotionCtx: emotionCtx,
      postureCtx: postureCtx,
      displayClock: _scope.time().displayClock,
      physiology: ClimaxEval.physiologyFor(speaker),
    );
    this.raw = raw ?? '';
    debugPrint(
      '[ReplyFacts] fused call for '
      '${[if (askClimax) 'climax', if (askPockets) 'pockets', if (askPosture) 'posture'].join('+')}'
      ' → ${raw == null ? 'FAILED (passes skip)' : '${raw.length} chars'}',
    );
  }
}
