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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/group_speaker_resolution.dart' as speakers;

class RegenReplay {
  RegenReplay(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  RealismGraph get _g => _d.doors.graph();
  SessionStore get _sessions => _d.doors.sessions();

  AfterglowPass get _afterglow => _g.afterglow;
  void _applyMoodDecay() => _g.restores.applyMoodDecay();
  StoryClockReader get _clockReader => _g.clockReader;
  Timer? get _evalChunkTimer => _g.evalStatus.chunkTimer;
  set _evalChunkTimer(Timer? t) => _g.evalStatus.chunkTimer = t;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  set _isEvaluatingRealism(bool v) => _g.evalStatus.evaluating = v;
  NeedsPass get _needsPass => _g.needsPass;
  NeedsSimulation get _needsSimulation => _g.needs;
  Map<String, dynamic>? get _pendingRealismMetadata => _g.registers.pending;
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _g.registers.pending = v;
  PocketsRewinds get _pocketsRewinds => _g.pocketsRewinds;
  bool get _realismEvalCancelled => _g.evalStatus.cancelled;
  set _realismEvalCancelled(bool v) => _g.evalStatus.cancelled = v;
  String get _realismEvalStreamText => _g.evalStatus.streamText;
  set _realismEvalStreamText(String v) => _g.evalStatus.streamText = v;
  RealismJudges get _realismJudges => _g.judges;
  void _restoreRealismStateForSpeaker(ChatMessage msg, {bool restoreClock = false}) => _g.restores.forSpeaker(msg, restoreClock: restoreClock);
  Future<void> _saveChat({bool replaceAll = false}) => _sessions.save(replaceAll: replaceAll);

  CharacterCard? resolveGroupSpeakerForMessage(ChatMessage msg) => speakers.resolveGroupSpeakerForMessage(_groupCharacters, msg);

  Future<bool> replayRegenJudges(ChatMessage lastMsg) async {
    _isEvaluatingRealism = true;
    _realismEvalStreamText = '';
    _d.notify();

    void handleChunk(String chunk) {
      _realismEvalStreamText += chunk;
      _evalChunkTimer?.cancel();
      _evalChunkTimer = Timer(const Duration(milliseconds: 150), () {
        try {
          _d.notify();
        } catch (_) {
          /* no-op */
        }
      });
    }

    if (_needsPass.active && _needsSimulation.vector.isNotEmpty) {
      _pendingRealismMetadata ??= {};
      _pendingRealismMetadata!['needs_pre_turn_vector'] = Map<String, int>.from(_needsSimulation.vector);
      _pendingRealismMetadata![kNeedsPreTurnCarry] = Map<String, double>.from(_needsSimulation.wearCarry);
    }

    _applyMoodDecay();
    _afterglow.tickPerReply();

    await _realismJudges.runPreGenJudges(onChunk: handleChunk, logSpeakerName: _session.activeCharacter?.name);

    if (_realismEvalCancelled) {
      debugPrint('[Realism] Evaluation cancelled during regenerate, aborting');
      _session.messages.add(lastMsg);
      _clockReader.applyTipClock();
      _restoreRealismStateForSpeaker(lastMsg);
      _pocketsRewinds.restoreFromStamp(lastMsg, after: true);
      _pendingRealismMetadata = null;
      _realismEvalCancelled = false;
      _evalChunkTimer?.cancel();
      _evalChunkTimer = null;
      _isEvaluatingRealism = false;
      _d.notify();
      await _saveChat();
      return false;
    }

    _evalChunkTimer?.cancel();
    _evalChunkTimer = null;
    _isEvaluatingRealism = false;
    _d.notify();
    return true;
  }
}
