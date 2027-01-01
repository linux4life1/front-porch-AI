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
import 'package:front_porch_ai/services/chat/chat_defaults.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class PostGenPasses {
  PostGenPasses(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  SessionStore get _sessions => _d.doors.sessions();
  ControlsDoor get _controls => _d.doors.controls();
  CastDoor get _cast => _d.doors.cast();
  StorageService get _storageService => _d.services.storage;
  LlmLanes get _lanes => _d.services.lanes;
  String _getCharacterIdFromCard(CharacterCard card) => _session.characterIdFor(card);

  GroupChat? get _activeGroup => _session.activeGroup;
  AfterglowPass get _afterglow => _g.afterglow;
  AwayPulseState get _awayPulse => _cast.away.state;
  bool get _clockRunning => _controls.clockRunning;
  StoryClockWriter get _clockWriter => _g.clockWriter;
  GrowthDesk get _growthDesk => _g.growthDesk;
  bool _isGuestAuthoredMessage(ChatMessage m) => _cast.guests.isGuestAuthoredMessage(m);
  NeedsPass get _needsPass => _g.needsPass;
  PocketsPass get _pocketsPass => _g.pocketsPass;
  RealismDance get _realismDance => _g.dance;
  RealismEvals get _realismEvals => _g.evals;
  RealismJudges get _realismJudges => _g.judges;
  RealismSnapshot get _realismSnapshot => _g.snapshot;
  RelationshipService get _relationshipService => _g.relationship;
  ReplyFacts get _replyFacts => _g.replyFacts;
  Future<void> _runPostGenNeedsChecks(String responseText) => _g.restores.runPostGenNeedsChecks(responseText);
  Future<void> _saveChat({bool replaceAll = false}) => _sessions.save(replaceAll: replaceAll);
  TimeService get _timeService => _g.time;

  Future<void> run(GenTurn t, String newPart, String finalResponse) async {
    CharacterCard? lentTo;
    try {
      await _lanes.openWorkerLane();
      if (_activeGroup != null && finalResponse.isNotEmpty && t.mode != GenerationMode.continue_) {
        await _e.group.scoreCastFeelings(t.speakingCharacter, finalResponse);
      }
      if (_activeGroup != null) {
        _session.activeCharacter = t.speakingCharacter;
        lentTo = t.speakingCharacter;
        final sid = _getCharacterIdFromCard(t.speakingCharacter);
        if (sid.isNotEmpty) {
          _realismDance.loadIntoScalars(sid);
        }
      }

      final scoredReply = t.mode == GenerationMode.continue_ ? (_isGuestAuthoredMessage(t.streamTarget) ? '' : newPart.trim()) : finalResponse;
      if (t.mode == GenerationMode.continue_ || !_clockRunning) {
        _timeService.clearBodyBeat();
      }
      if (_p.postGenAbortRequested) {
        debugPrint(
          '[Clock] running=$_clockRunning '
          'source=${_timeService.clockGateSource} '
          'porchLife='
          '${_storageService.realismSettings.passageOfTimeDefault} '
          'reason=abort',
        );
      } else {
        await _e.postGen.maybeAdvanceStoryClockAfterReply(t);
        if (_p.postGenAbortRequested) {
          _clockWriter.abortSlotClockIfThisTurnTicked(() => t.streamTarget, isContinue: t.mode == GenerationMode.continue_);
        } else {
          _needsPass.wearBodiesAfterClock(t.mode, t.streamTarget);
          _e.entry.tickRefractoryAfterClock(t);
        }
      }
      if (scoredReply.isNotEmpty && !_p.postGenAbortRequested) {
        // The old stance belongs to the shared scene before departure.
        // Neither posture evaluator should carry it into the new reply.
        // Post-reply judges can already see the new row. Look back to the
        // previous turn for reentry, keeping Continue on its existing row.
        final reentry = _g.returningFromCutaway(
          currentReply: t.mode == GenerationMode.continue_ ? null : t.streamTarget,
        );
        if (reentry) _relationshipService.setSpatialStance('');
        try {
          await Future.wait([_runPostGenNeedsChecks(scoredReply), Future<void>.delayed(kEvalDispatchStagger).then((_) => _replyFacts.prefetch(scoredReply))]);
        } catch (e) {
          if (!_p.postGenAbortRequested) rethrow;
        }
        if (_p.postGenAbortRequested) {
          _replyFacts.raw = null;
        } else {
          await _afterglow.runClimaxPass(scoredReply);
          await _pocketsPass.run(scoredReply, asContinuation: t.mode == GenerationMode.continue_);
          {
            final fused = _replyFacts.raw;
            if (fused != null) {
              final posture = SceneTimeEvaluator.parsePosture(fused);
              if (posture != null) {
                _relationshipService.setSpatialStance(posture);
              }
              debugPrint(
                '[Realism:Posture] ${_relationshipService.spatialStance} '
                '(fused reply-facts)',
              );
            } else {
              // The speaker view predates streaming. Include only this
              // actor's landed reply when establishing their new position.
              final view = _g.turnTranscript;
              if (reentry && view != null && !view.contains(t.streamTarget)) {
                _g.turnTranscript = [...view, t.streamTarget];
              }
              try {
                await _realismEvals.evaluatePhysicalStateCall(postureOnly: true);
              } finally {
                if (reentry) _g.turnTranscript = view;
              }
            }
          }
          // AFK / Dynamic Responses is a solitary montage of the member's
          // own day: its cue tells the model not to notice or mention the
          // user. The glance would answer "not with the user" from that
          // montage and, in a group, flip every speaker Away after their
          // own AFK turn — skipping the cast out of its own auto-play.
          // AFK never moves the scene (locations-within-worlds §3), so it
          // must not move presence either; the next real reply scores again.
          if (_activeGroup == null || !t.autonomous) {
            await _realismJudges.runWithUserPass(scoredReply);
          }
          // AFK montages are not scene turns: they neither move the glance
          // nor feed the present-speaker cadence that drives the away pulse.
          if (_activeGroup != null &&
              t.guestSpeaker == null &&
              !t.autonomous &&
              t.mode == GenerationMode.normal &&
              !_awayPulse.consumingReturnSpeak &&
              scoredReply.trim().isNotEmpty) {
            _awayPulse.presentSpeakerTurns++;
          }
          _replyFacts.raw = null;
        }
      }

      if (!_p.postGenAbortRequested) {
        await _realismSnapshot.restampPostGen(t.streamTarget);
        if (_clockRunning && t.mode != GenerationMode.continue_) {
          _clockWriter.writeSlotClock(t.streamTarget, kind: SlotClockWrite.tick);
        }

        if (lentTo != null) {
          _e.group.endSpeakerLoan(lentTo);
          lentTo = null;
        }

        if (_activeGroup != null && finalResponse.isNotEmpty && _session.messages.isNotEmpty) {
          final sid = _getCharacterIdFromCard(t.speakingCharacter);
          if (sid.isNotEmpty) {
            _realismDance.saveScalarsIntoGroup(sid);
          }
        }

        if (t.mode == GenerationMode.normal || (t.mode == GenerationMode.continue_ && scoredReply.isNotEmpty)) {
          _needsPass.attachDeltaChipToLastMessage();
        }

        if (t.mode != GenerationMode.continue_ || scoredReply.isNotEmpty) {
          await _saveChat();
          _d.notify();
        }
      } else {
        _clockWriter.abortSlotClockIfThisTurnTicked(() => t.streamTarget, isContinue: t.mode == GenerationMode.continue_);
      }
    } finally {
      await _lanes.closeWorkerLane();
      if (lentTo != null) _e.group.endSpeakerLoan(lentTo);
    }

    final turnTraffic = EvalTraffic.current.flushTurn();
    if (turnTraffic != null) debugPrint(turnTraffic);

    if (!_p.postGenAbortRequested) {
      _e.side.maybeRunJournalPass();

      _growthDesk.maybeRunGrowthPass();

      if (t.mode == GenerationMode.normal) {
        if (t.guestSpeaker == null) _e.promises.maybeRunPromiseDebtPass(t.speakingCharacter);
      }

      _e.side.maybeKickDreamPrefetch();

      _e.side.maybeEmbedMessages();

      if (t.mode == GenerationMode.normal) {
        _e.entry.maybeRunPeriodicEvals();
      }
    }
  }
}
