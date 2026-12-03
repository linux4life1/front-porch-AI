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
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'chance_reveal.dart';
import 'group_speakers.dart';
import 'idle_stage.dart';
import 'send_deps.dart';
import 'send_gates.dart';
import 'send_handoff.dart';
import 'send_turn.dart';
import 'try_again.dart';

export 'chance_reveal.dart';
export 'group_speakers.dart';
export 'idle_stage.dart';
export 'send_deps.dart';
export 'send_gates.dart';
export 'send_handoff.dart';
export 'send_turn.dart';
export 'try_again.dart';

bool _sendWaitingOnSettle = false;

class SendSpine {
  SendSpine(this.deps);

  final SendDeps deps;

  late final SendGates gates = SendGates(this);
  late final SendTurn sendTurn = SendTurn(this);
  late final SendHandoff handoff = SendHandoff(this);
  late final TryAgain tryAgain = TryAgain(this);
  late final GroupSpeakers speakers = GroupSpeakers(this);
  late final ChanceReveal chanceReveal = ChanceReveal(this);
  late final RecapControls recap = RecapControls(this);
  late final IdleStage idle = IdleStage(this);

  Future<void> _sendChain = Future.value();

  bool get isSendWaitingOnSettle => _sendWaitingOnSettle;

  ChatSessionState get session => deps.session;
  StorageService get storage => deps.services.storage;
  TurnEngine get engine => deps.doors.engine();
  PromptAssembler get prompts => deps.doors.prompts();
  RealismGraph get graph => deps.doors.graph();
  ControlsDoor get controls => deps.doors.controls();
  SessionStore get sessions => deps.doors.sessions();
  CastDoor get cast => deps.doors.cast();
  EntryDoor get entry => deps.doors.entry();
  ObjectivesDoor get objectives => deps.doors.objectives();
  MediaDoor get media => deps.doors.media();
  void notify() => deps.notify();
  String characterIdFor(CharacterCard card) => deps.session.characterIdFor(card);
  Future<void> saveChat({bool replaceAll = false}) => sessions.save(replaceAll: replaceAll);

  void enterCallModelSwap() => prompts.callSwap.enter();

  void exitCallModelSwap() => prompts.callSwap.exit();

  MediaDoor get mediaDoor => media;
  bool get _isGenerating => engine.progress.isGenerating;
  set _realismEvalCancelled(bool v) => graph.evalStatus.cancelled = v;
  bool get _absenceAckPending => sessions.absenceAckPending;
  set _absenceAckPending(bool v) => sessions.absenceAckPending = v;
  bool get _absenceAckConsumed => sessions.absenceAckConsumed;
  set _absenceAckConsumed(bool v) => sessions.absenceAckConsumed = v;
  set _pendingIdleCue(String? v) => cast.idle.pendingIdleCue = v;
  TimeService get _timeService => graph.time;
  bool get _clockRunning => controls.clockRunning;
  ToolTransportProbe get _toolProbe => graph.transport.probe;
  String get _evalBackendIdentity => graph.transport.backendIdentity;
  UserTurnHold get _userTurn => controls.userTurn;
  Future<void> _waitForTurnToSettle() => entry.cover.waitForTurnToSettle();
  void _setGuestStatus(String? msg, {bool isError = false, bool sticky = false}) =>
      cast.guests.setStatus(msg, isError: isError, sticky: sticky);
  Future<void> setStoryClock(DateTime clock) => controls.clock.setStoryClock(clock);

  void seedPocketsFromCards() {
    if (!storage.realismSettings.pocketsEnabled) return;
    graph.pocketsLedger.seedPocketsFromCards();
  }

  Future<void> sendMessage(String text, {Uint8List? imageBytes}) async {
    if (text.trim().isEmpty && imageBytes == null) return;
    final busy = gates.busyReason;
    if (busy != null) {
      if (busy == kSkipAskPending) {
        _setGuestStatus(kSkipAskPending, isError: true);
      }
      return;
    }
    final testing = gates.sendRefusal(text, withImage: imageBytes != null);
    if (testing != null) {
      _setGuestStatus(testing, isError: true);
      return;
    }
    final skipTag = SkipTag.parse(text);
    if (skipTag.error != null) {
      _setGuestStatus(skipTag.error, isError: true);
      return;
    }
    final lookup = parseLookupForce(skipTag.body);
    if (lookup.attempted) {
      final block =
          lookup.error ??
          lookupForceUnavailable(
            webQuery: lookup.webQuery,
            wikiQuery: lookup.wikiQuery,
            webEnabled: storage.webSearchSettings.webSearchDefault,
            hasWiki: mediaDoor.wikiLookupAvailable,
          );
      if (block != null) {
        mediaDoor.announceLookupForce(block);
        return;
      }
    }
    final outbound = lookup.accepted ? lookup.userText : skipTag.body;
    final trimmed = outbound.trim();
    final command =
        !lookup.accepted && imageBytes == null && trimmed.startsWith('/') && deps.services.characters() != null;
    if (command && skipTag.present) {
      _setGuestStatus(kSkipAfterCommand, isError: true);
      return;
    }
    final previousSend = _sendChain;
    final sendGate = Completer<void>();
    _sendChain = sendGate.future;
    try {
      await previousSend;
    } catch (_) { /* no-op */ }
    if (_isGenerating) {
      sendGate.complete();
      return;
    }
    try {
      if (engine.progress.isPostGenerating) {
        _sendWaitingOnSettle = true;
        notify();
      }
      await _waitForTurnToSettle();
    } finally {
      if (_sendWaitingOnSettle) {
        _sendWaitingOnSettle = false;
        notify();
      }
      if (!sendGate.isCompleted) sendGate.complete();
    }
    if (_isGenerating) return;
    final backgroundTraffic = EvalTraffic.current.flushBackground();
    if (backgroundTraffic != null) debugPrint(backgroundTraffic);
    if (_absenceAckPending) {
      if (_absenceAckConsumed) {
        _absenceAckPending = false;
      } else {
        _absenceAckConsumed = true;
      }
    }
    _realismEvalCancelled = false;
    deps.doors.actions().clearSuggestions();
    seedPocketsFromCards();
    graph.pocketsLedger.dropConsumedItemIntros();

    mediaDoor.resolveImagePromptReview(null);

    _pendingIdleCue = null;

    if (skipTag.present && trimmed.isEmpty && imageBytes == null) {
      final to = skipTag.verdict!.landing(_timeService.clock);
      if (!_clockRunning || to == null) {
        _setGuestStatus(kSkipNeedsClock, isError: true);
        return;
      }
      await setStoryClock(to);
      _setGuestStatus('Skipped ahead to ${_timeService.displayClock}.');
      return;
    }

    final bareSpeaker = command || imageBytes != null || skipTag.present || entry.director.directing
        ? null
        : cast.guests.bareAddressSpeaker(trimmed);
    if (bareSpeaker != null) {
      await cast.away.pulseBeforeBareAddress(bareSpeaker, trimmed);
      await engine.entry.commandHandler().handle('/speak ${bareSpeaker.name}');
      return;
    }
    if (command) {
      final handled = await engine.entry.commandHandler().handle(trimmed);
      if (handled) return;
    }

    _toolProbe.beginUserSend();
    mediaDoor.beginUserSend();
    try {
      _userTurn.open(); // Porch Life's Realism waits for the whole turn.
      await sendTurn.run(outbound: outbound, imageBytes: imageBytes, skipTag: skipTag, lookup: lookup);
    } finally {
      _toolProbe.endUserSend(_evalBackendIdentity);
      _userTurn.close();
    }
  }
}
