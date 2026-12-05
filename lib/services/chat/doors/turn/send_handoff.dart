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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'send_spine.dart';

class SendHandoff {
  SendHandoff(this._s);

  final SendSpine _s;

  ChatSessionState get _session => _s.session;
  StorageService get _storageService => _s.storage;
  RealismGraph get realism => _s.graph;
  TurnEngine get turnEngine => _s.engine;
  MediaDoor get mediaDoor => _s.media;
  CastDoor get _cast => _s.cast;
  GroupChat? get _activeGroup => _session.activeGroup;
  SceneGuestState get _sceneGuest => _cast.guests.state;
  bool get _realismEvalCancelled => realism.evalStatus.cancelled;
  set _realismEvalCancelled(bool v) => realism.evalStatus.cancelled = v;
  NeedsSimulation get _needsSimulation => realism.needs;
  NeedsPass get _needsPass => realism.needsPass;
  RealismSnapshot get _realismSnapshot => realism.snapshot;
  RealismDance get _realismDance => realism.dance;
  TimeService get _timeService => realism.time;
  bool get _realismActiveThisMode => realism.realismActiveThisMode;
  bool get _clockRunning => _s.controls.clockRunning;
  bool get _isTurnBusy => turnEngine.isTurnBusy;
  bool get _entrancesInFlight => _s.entry.entrancesInFlight;
  set _hasCompletedExchange(bool v) => _cast.idle.hasCompletedExchange = v;
  void _resetIdleTimer() => _cast.idle.resetIdleTimer();
  void _applyMoodDecay() => realism.restores.applyMoodDecay();
  void _exitCallEvalModelSwap() => _s.exitCallModelSwap();
  Future<void> _saveChat() => _s.saveChat();
  void notifyListeners() => _s.notify();
  bool _sceneChanged(String? token) => _cast.sceneChanged(token);
  Future<void> generateGuestTurn(CharacterCard guest) =>
      _cast.guests.generateGuestTurn(guest);
  Future<void> _runAwayPulse({
    required String userText, required bool fromUserSend,
  }) => _cast.away.runAwayPulse(userText: userText, fromUserSend: fromUserSend);

  Future<void> sendDecayAndGenerate({
    required CharacterCard? addressedGuest, required ChatMessage userMsg, required String? imagePath, required String? sessionToken, String? forcedWebQuery, String? forcedWikiQuery,
  }) async {
    await scoreUserTurnBeforeReply(
      userMsg: userMsg, addressedGuest: addressedGuest,
    );

    if (_realismEvalCancelled) {
      _exitCallEvalModelSwap();
      _needsSimulation.consumePendingCatastrophe();
      await _saveChat();
      _realismEvalCancelled = false;
      notifyListeners();
      return;
    }

    if (addressedGuest != null) {
      mediaDoor.armForcedLookup(
        webQuery: forcedWebQuery, wikiQuery: forcedWikiQuery,
      );
      await generateGuestTurn(addressedGuest);
    } else {
      if (_activeGroup != null) {
        await _runAwayPulse(
          userText: AtMentionText.routingText(userMsg), fromUserSend: true,
        );
      }
      mediaDoor.armForcedLookup(
        webQuery: forcedWebQuery, wikiQuery: forcedWikiQuery,
      );
      await turnEngine.generate(GenerationMode.normal, directUserSend: true);
    }
    if (_session.messages.isNotEmpty &&
        _session.messages.last.text == kBackendDownNotice) {
      return;
    }
    _hasCompletedExchange = true;
    if (_storageService.generationSettings.dynamicResponses &&
        _s.deps.doors.sessions().genSettings.soloScenario == null) {
      debugPrint(
        '[DynamicResponses] First exchange done, arming idle timer (interval=${_storageService.generationSettings.dynamicResponseInterval}s)',
      );
      _resetIdleTimer();
    }


    await maybeRunSceneGuestChimeIns(
      userText: userMsg.promptText, typedText: AtMentionText.routingText(userMsg), exclude: addressedGuest,
    );

    if (imagePath != null) {
      await mediaDoor.runVisionPhotoCaption(userMsg, imagePath, sessionToken);
    }
  }

  Future<void> scoreUserTurnBeforeReply({
    required ChatMessage userMsg, CharacterCard? addressedGuest,
  }) async {
    if (_activeGroup == null &&
        _s.deps.doors.sessions().genSettings.soloScenario != null) {
      return;
    }
    if (addressedGuest == null && _activeGroup == null) {
      stampUserTurnBaseline(userMsg);
    }
    if (addressedGuest == null && _activeGroup == null) {
      _needsPass.stampPreTurn();
    }
    if (_realismActiveThisMode && addressedGuest == null) {

      if (_activeGroup == null) {
        _applyMoodDecay();
      }
      if (_activeGroup == null) {
        realism.afterglow.tickPerReply();
      }

      if (_activeGroup == null && _session.activeCharacter != null) {
        await _realismDance.evaluateForUpcomingSpeaker(
          _session.activeCharacter!,
        );
      }
    } else if (_clockRunning && addressedGuest == null) {
      if (_session.messages.isNotEmpty) {
        final last = _session.messages.last;
        if (last.isUser) {
          last.metadata = {
            ...?last.metadata, 'story_day': _timeService.dayCount,
          };
        }
      }
      await _saveChat();
      notifyListeners();
    }
  }

  Future<void> maybeRunSceneGuestChimeIns({
    required String userText, String? typedText, CharacterCard? exclude,
  }) async {
    if (_activeGroup != null ||
        _sceneGuest.cards.isEmpty || _isTurnBusy || _entrancesInFlight) {
      return;
    }
    final primaryResponse =
        _session.messages.isNotEmpty && !_session.messages.last.isUser ? _session.messages.last.displayText : '';
    final token = _session.currentSessionId;
    await turnEngine.entry.sceneGuestDirector().runChimeIns(
      userText: userText, typedText: typedText, primaryResponse: primaryResponse, isContextValid: () => !_sceneChanged(token) && _activeGroup == null, exclude: exclude,
    );
  }

  void stampUserTurnBaseline(ChatMessage userMsg) {
    if (!userMsg.isUser) return;
    if (!_realismActiveThisMode && !_needsPass.active) return;
    final meta = userMsg.metadata ??= <String, dynamic>{};
    if (meta[kRealismPreTurn] is Map) return;
    meta[kRealismPreTurn] = _realismSnapshot.capture(
      preTurn: Map<String, int>.from(_needsSimulation.vector),
    );
  }

  void stampGroupUserTurnBaseline(String charId) {
    final i = _session.messages.lastIndexWhere((m) => m.isUser);
    if (i < 0) return;
    final meta = _session.messages[i].metadata ??= <String, dynamic>{};
    final raw = meta[kRealismPreTurnBySpeaker];
    final bySpeaker = raw is Map
        ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    if (bySpeaker[charId] is Map) return;
    _realismDance.loadIntoScalars(charId);
    bySpeaker[charId] = _realismSnapshot.capture(
      preTurn: Map<String, int>.from(_needsSimulation.vector),
    );
    meta[kRealismPreTurnBySpeaker] = bySpeaker;
  }
}
