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
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/persona/persona.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'send_spine.dart';

class SendTurn {
  SendTurn(this._s);

  final SendSpine _s;

  ChatSessionState get _session => _s.session;
  StorageService get _storageService => _s.storage;
  RealismGraph get realism => _s.graph;
  MediaDoor get mediaDoor => _s.media;
  CastDoor get _cast => _s.cast;
  ControlsDoor get _controls => _s.controls;
  ChanceTime get _chance => _controls.chance;
  bool get _clockRunning => _controls.clockRunning;
  TimeService get _timeService => realism.time;
  DreamService get _dreamService => realism.dreams;
  JournalStore get _journalStore => realism.journalStore;
  String get _characterEmotion => realism.registers.emotion;
  LorebookScanner get _lorebookScanner => realism.lore.scanner;
  ChaosModeService get _chaosModeService => realism.chaos;
  PorchMemoryImportService get _porchMemoryImport => realism.porchImport;
  RealismScope _realismScope() => realism.scope;
  PlayerSkip _buildPlayerSkip() => realism.playerSkip();
  bool get _isNewChat => _s.sessions.isNewChat;
  set _isNewChat(bool v) => _s.sessions.isNewChat = v;
  set _lastUserMessageAt(DateTime? at) => _s.prompts.lastUserMessageAt = at;
  Future<void> _saveChat() => _s.saveChat();
  void notifyListeners() => _s.notify();
  bool _sceneChanged(String? token) => _cast.sceneChanged(token);
  void _setGuestStatus(String? msg, {bool isError = false}) => _cast.guests.setStatus(msg, isError: isError);
  Future<void> _commitPendingMemberExit() => _cast.roster.commitPendingMemberExit();
  void _clearExitUndo() => _cast.guests.clearExitUndo();
  void _cancelIdleTimer() => _cast.idle.cancelIdleTimer();
  CharacterCard? _directAddressRoutedGuest(String promptText) => _cast.guests.directAddressRoutedGuest(promptText);
  Future<bool> _bridgeLongSkip({required DateTime from, required int skipped, required ChatMessage skipLine, required String? token}) =>
      _cast.stage.bridgeLongSkip(from: from, skipped: skipped, skipLine: skipLine, token: token);
  bool checkAndTickChaosPressure() => _chance.checkAndTickChaosPressure();
  List<String> spinWheelEvents({GroupMemberRealism? memberBag}) => _chance.spinWheelEvents(memberBag: memberBag);
  String get chanceTimeSpeakerName => _s.chanceReveal.chanceTimeSpeakerName;
  void _enterCallEvalModelSwap() => _s.enterCallModelSwap();
  void _exitCallEvalModelSwap() => _s.exitCallModelSwap();
  Future<SkipVerdict?> _askSkip(PendingSkip question, String? token) => _s.gates.askSkip(question, token);

  Future<void> _maybeCheckTaskCompletionSync() => _s.objectives.completion.maybeCheckSync();

  Future<void> run({required String outbound, required Uint8List? imageBytes, required SkipTag skipTag, required LookupForceParse lookup}) async {
    await _commitPendingMemberExit();
    _clearExitUndo();

    final directing = _s.entry.director.directing;
    final imagePath = directing ? null : await mediaDoor.persistTurnImage(imageBytes);

    final speaker = _s.deps.services.personas.persona;
    final cleaned = directing ? outbound : _cast.guests.shownUserText(outbound);
    final shown = cleaned.isEmpty && imageBytes == null ? outbound : cleaned;
    final userMsg = directing
        ? directorNoteMessage(outbound)
        : ChatMessage(
            text: shown,
            sender: speaker.name,
            isUser: true,
            metadata: {
              kUserPersonaIdMeta: speaker.id,
              if (shown != outbound) kAtMentionRawTextMeta: outbound,
              if (imagePath != null) ...{'is_user_image': true, 'image_path': imagePath},
            },
          );
    final sessionToken = _session.currentSessionId;
    _cast.memory.stamp(userMsg);
    _session.messages.add(userMsg);
    await _saveChat();
    notifyListeners();

    _dreamService.checkRollover(sessionId: _session.currentSessionId, dayCount: _timeService.dayCount);
    final parkedDream = _dreamService.takePrefetch(_session.currentSessionId);
    if (parkedDream != null) {
      try {
        final dream = await parkedDream.dream;
        if (_sceneChanged(sessionToken)) return;
        if (dream != null) {
          _session.messages.insert(
            _session.messages.length - 1,
            ChatMessage(text: dream, sender: parkedDream.ownerName, isUser: false, characterId: parkedDream.ownerCharacterId, metadata: {'is_dream': true}),
          );
          notifyListeners();
          await _journalStore.addCard(
            sessionId: sessionToken!,
            characterId: parkedDream.ownerId,
            content: dream,
            category: 'moment',
            kind: 'dream',
            emotionLabel: _characterEmotion.isEmpty ? null : _characterEmotion,
            storyDay: _timeService.dayCount,
            storyClock: _timeService.storyClockIso,
            maxCards: _storageService.memorySettings.journalMaxCards,
          );
          await _saveChat();
        }
      } catch (e) {
        debugPrint('[Dreams] skipped: $e');
      }
    }

    if (imagePath != null) {
      final stillHere = await mediaDoor.runBlindPhotoCaption(userMsg, imagePath, sessionToken);
      if (!stillHere) return;
    }

    _cancelIdleTimer();

    if (_isNewChat) {
      _isNewChat = false;
      debugPrint('[sendMessage] Cleared new chat flag, memories now allowed');
    }

    _lastUserMessageAt = DateTime.now();

    _lorebookScanner.scanLatest();

    _chance.clearDeliveredPendingsAllOwners();
    unawaited(_porchMemoryImport.clearAfterAcceptedUserTurn());

    final routingText = AtMentionText.routingText(userMsg);
    var addressedGuest = _directAddressRoutedGuest(routingText);
    if (addressedGuest != null) {
      _s.cast.guests.clearNextQueuedGuest();
    } else if (!_s.cast.guests.hostIsAddressed(routingText)) {
      addressedGuest = _s.cast.guests.takeNextQueuedGuest();
    }

    final soloScenario =
        _session.activeGroup == null &&
        _s.deps.doors.sessions().genSettings.soloScenario != null;
    final chaosGate = addressedGuest == null && !soloScenario
        ? _chance.chaosGateForTurn() : null;
    var chaosFired = false;
    if (chaosGate != null) {
      final gateBag = chaosGate.bag;
      final fires = gateBag == null ? checkAndTickChaosPressure() : _chaosModeService.checkAndTickMember(gateBag);
      if (fires) {
        chaosFired = true;
        _chance.completer = Completer<void>();
        _chance.pendingTrigger = true;
        final webWheel = spinWheelEvents(memberBag: gateBag);
        _chance.webEvent = webWheel.isNotEmpty ? webWheel.first : 'Fate intervenes in an unexpected way.';
        _chance.webName = chanceTimeSpeakerName;
        notifyListeners(); // UI observes this to show the wheel
        await _chance.completer!.future;
        _chance.completer = null;
        _chance.webEvent = null;
        _chance.webName = null;
      }
    }

    if (addressedGuest == null) _enterCallEvalModelSwap();

    _controls.bogeys.oweRoll(!chaosFired && addressedGuest == null ? _chance.bogeyOwnerId() : null);

    if (_clockRunning) {
      final innerDays = InnerLifeDays(_realismScope());
      final before = _timeService.clock;
      final skipped = await _buildPlayerSkip().apply(
        outbound,
        exact: skipTag.verdict,
        recent: recentExchange(_session.messages.sublist(0, _session.messages.length - 1), take: 4),
        stale: () => _sceneChanged(sessionToken),
        ask: (question) => _askSkip(question, sessionToken),
      );
      if (_sceneChanged(sessionToken)) {
        _exitCallEvalModelSwap();
        return;
      }
      await realism.episodeCrumbs.maybeMint(before, _timeService.clock);
      if (_timeService.bodyBeatLivedOwed) {
        LongSkipSettle(_realismScope()).settle();
      }
      innerDays.record(userMsg);
      if (skipped >= kLongSkipMinutes) {
        final stillHere = await _bridgeLongSkip(from: before, skipped: skipped, skipLine: userMsg, token: sessionToken);
        if (!stillHere) {
          _exitCallEvalModelSwap();
          return;
        }
      }
    } else if (skipTag.present) {
      _setGuestStatus(kSkipNeedsClock, isError: true);
    }

    if (!soloScenario) await _maybeCheckTaskCompletionSync();

    await _s.handoff.sendDecayAndGenerate(
      addressedGuest: addressedGuest,
      userMsg: userMsg,
      imagePath: imagePath,
      sessionToken: sessionToken,
      forcedWebQuery: lookup.accepted ? lookup.webQuery : null,
      forcedWikiQuery: lookup.accepted ? lookup.wikiQuery : null,
    );
  }
}
