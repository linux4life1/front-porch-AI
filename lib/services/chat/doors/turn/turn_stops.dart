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
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class TurnStops {
  TurnStops(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  SessionStore get _sessions => _d.doors.sessions();
  ControlsDoor get _controls => _d.doors.controls();
  CastDoor get _cast => _d.doors.cast();
  StorageService get _storageService => _d.services.storage;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  LlmLanes get _lanes => _d.services.lanes;
  String _getCharacterIdFromCard(CharacterCard card) => _session.characterIdFor(card);
  bool get _skipAsked => _d.doors.send().gates.skipAsked;
  bool get _isImporting => _d.doors.importer().isImporting;

  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  GroupRealismStore get _groupStore => _g.groups;
  set _isCancellingRealismEval(bool v) => _g.evalStatus.cancelling = v;
  bool get _isEvaluatingRealism => _g.evalStatus.evaluating;
  set _isEvaluatingRealism(bool v) => _g.evalStatus.evaluating = v;
  bool get _isProcessingGreeting => _cast.baseline.isProcessingGreeting;
  set _isProcessingGreeting(bool v) => _cast.baseline.isProcessingGreeting = v;
  ItemCardJournal get _itemCards => _g.itemCards;
  bool get _needsSimEnabled => _controls.needsSimEnabled;
  NeedsSimulation get _needsSimulation => _g.needs;
  void _noteStoppedReply({required bool replyKept}) => _cast.guests.noteStoppedReply(replyKept: replyKept);
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _g.registers.pending = v;
  PocketsLedger get _pocketsLedger => _g.pocketsLedger;
  PocketsRewinds get _pocketsRewinds => _g.pocketsRewinds;
  set _realismEvalCancelled(bool v) => _g.evalStatus.cancelled = v;
  set _realismEvalStreamText(String v) => _g.evalStatus.streamText = v;
  Future<void> _saveChat({bool replaceAll = false}) => _sessions.save(replaceAll: replaceAll);
  SceneGuestState get _sceneGuest => _cast.guests.state;

  void clearPostGenAbortFlags() {
    _p.postGenAbortRequested = false;
    _isCancellingRealismEval = false;
    _realismEvalCancelled = false;
  }

  Future<bool> yieldSettlingTurn() async {
    if (_p.isGenerating || _isImporting || _skipAsked) return false;
    if (!_p.isPostGenerating) {
      clearPostGenAbortFlags();
      return true;
    }
    _p.postGenAbortRequested = true;
    _isCancellingRealismEval = true;
    _realismEvalCancelled = true;
    _lanes.abortAll();
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (_p.isPostGenerating && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    final done = !_p.isPostGenerating;
    if (done) clearPostGenAbortFlags();
    return done;
  }

  Future<void> continueGeneration() async {
    if (_session.messages.isEmpty || _sceneGuest.busy) return;
    if (_p.isGenerating || _isImporting || _skipAsked) return;
    if (_p.isPostGenerating) await _e.waitForTurnToSettle();

    if (!_session.messages.last.isUser &&
        _session.messages.last.sender != 'System' &&
        _session.messages.last.activeMetadata?['is_dream'] != true &&
        _session.messages.last.activeMetadata?['is_chance_time_narration'] != true) {
      await _e.generate(GenerationMode.continue_);
    }
  }

  void stopGeneration() {
    _needsSimulation.consumePendingCatastrophe();
    if (_p.isGenerating) {
      _p.cancelRequested = true;
      if (!_lanes.dropWaitingReplies()) _lanes.abortAll();
    }
  }

  Future<void> cancelAndWaitForGeneration() async {
    _needsSimulation.consumePendingCatastrophe();
    if (!_p.isGenerating) return;
    _p.cancelRequested = true;
    _lanes.dropWaitingReplies(); // not held up by the pass ahead; nothing is aborted
    while (_p.isGenerating) {
      await Future.delayed(const Duration(milliseconds: 10));
    }
  }

  void rewindPocketsForDeletedMessage(ChatMessage deleted, {required bool wasTail}) {
    if (wasTail) {
      _pocketsRewinds.restoreFromStamp(deleted, after: false);
      return;
    }
    unawaited(_itemCards.replant(deleted, key: 'item_cards_retired'));
    if (!_storageService.realismSettings.pocketsEnabled) return;
    final before = deleted.metadata?['pockets_before'];
    if (before is! Map) return;
    final speakerId = before['char'];
    if (speakerId is! String || speakerId.isEmpty) return;
    final othersBefore = <String, Pockets>{};
    final rawOthers = before['others'];
    if (rawOthers is List) {
      for (final o in rawOthers) {
        if (o is Map && o['char'] is String) {
          othersBefore[o['char'] as String] = Pockets.fromJson(o['record']);
        }
      }
    }
    final othersAfter = <String, Pockets>{};
    final rawAfter = deleted.activeMetadata?['pockets_after_others'];
    if (rawAfter is List) {
      for (final o in rawAfter) {
        if (o is Map && o['char'] is String) {
          othersAfter[o['char'] as String] = Pockets.fromJson(o['record']);
        }
      }
    }
    final ids = <String>{
      speakerId,
      ...othersBefore.keys,
      ...othersAfter.keys,
      if (_activeGroup != null)
        for (final c in _groupCharacters) _getCharacterIdFromCard(c),
      if (_activeGroup == null && _session.activeCharacter != null) _getCharacterIdFromCard(_session.activeCharacter!),
    };
    final live = <String, Pockets>{
      for (final id in ids)
        if (id.isNotEmpty && _pocketsLedger.pocketsWriteAllowed(id)) id: (_g.pocketsLedger.pocketsFor(id) ?? Pockets()).copy(),
    };
    invertDeletedPocketTurn(
      speakerId: speakerId,
      speakerBefore: Pockets.fromJson(before['record']),
      speakerAfter: pocketsStamp(deleted.activeMetadata?['pockets_after']),
      othersBefore: othersBefore,
      othersAfter: othersAfter,
      live: live,
    );
    for (final e in live.entries) {
      if (!_pocketsLedger.pocketsWriteAllowed(e.key)) continue;
      _g.pocketsLedger.setPocketsFor(e.key, e.value);
    }
  }

  Map<String, int> needsBeforeDelete(String? deletedSid) {
    if (_activeGroup != null && deletedSid != null) {
      return _groupStore.needsOnFor(deletedSid) ? Map<String, int>.from(_groupStore.needsOf(deletedSid)) : const <String, int>{};
    }
    if (!_needsSimEnabled || _activeGroup != null) {
      return const <String, int>{};
    }
    return Map<String, int>.from(_needsSimulation.vector);
  }

  Future<void> cancelRealismEval() async {
    _lanes.abortAll();
    _needsSimulation.consumePendingCatastrophe();

    if (!_isEvaluatingRealism && !_isProcessingGreeting && !_p.isPostGenerating) {
      debugPrint('[Realism] Cancel request ignored — no active realism eval.');
      return;
    }

    _isCancellingRealismEval = true;
    _realismEvalCancelled = true;
    _p.postGenAbortRequested = true;
    _d.notify();

    _noteStoppedReply(replyKept: _p.isPostGenerating && !_p.answeringUnansweredLine);

    debugPrint('[Realism] Realism eval cancel requested');
    _realismEvalStreamText = '';
    _g.mood.rollbackInner(_g.registers.pending);
    _pendingRealismMetadata = null;
    _isEvaluatingRealism = false;
    _isProcessingGreeting = false;
    _isCancellingRealismEval = false;
    _d.notify();
  }

  Future<void> haltStoppedTurn(GenTurn t, ChatMessage? target) async {
    _p.drainTimer?.cancel();
    _p.drainTimer = null;
    _p.tokenBuffer.clear();
    _p.isGenerating = false;
    _p.cancelRequested = false;
    _p.generationProgress = 0.0;
    _p.generationPhase = GenerationPhase.idle;
    _p.prefillStartTime = null;
    _p.prefillPromptTokens = 0;
    _p.generationStartTime = null;
    t.perfPoller?.cancel();
    t.perfPoller = null;
    _p.tokenBroadcast.add('__DONE__');
    if (_p.sentenceBuffer.trim().isNotEmpty) {
      _p.sentenceBroadcast.add(_p.sentenceBuffer.trim());
      _p.sentenceBuffer = '';
    }
    _p.sentenceBroadcast.add('__DONE__');
    if (t.originalModelName != null && _llmProvider != null) {
      _llmProvider!.openRouterService.configure(modelName: t.originalModelName);
    }
    t.discardEmptyScenarioDraft(_session.messages);
    if (target != null) {
      t.sealThinkClock();
      final closed = closeOpenThink(target.text);
      if (closed != target.text) target.text = closed;
    }
    await _saveChat();
    _d.notify();
  }
}
