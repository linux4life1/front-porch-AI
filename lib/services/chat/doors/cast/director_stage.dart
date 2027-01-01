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
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

class DirectorStage {
  DirectorStage(this._door, this._d);

  final CastDoor _door;
  final CastDeps _d;

  ChatSessionState get _session => _d.session;
  CastShellHooks get _h => _d.hooks;
  TurnEngine get _turn => _d.turn();
  SceneGuestState get _state => _door.guests.state;
  GuestFlow get _guests => _door.guests;
  DirectorScene get _scene => _door.directorScene;

  Future<bool> stepUserOffStage() async {
    if (_session.activeGroup == null || (_session.groupManager?.observerMode ?? false) || _turn.isTurnBusy) {
      return false;
    }
    await _door.roster.commitPendingMemberExit();
    _guests.clearExitUndo();
    if (_session.activeGroup == null) return false;
    final name = _d.personas.persona.name;
    final before = _session.messages.length;
    await _narrateUserStageBeat(userStepsOutDirective(name), before);
    _h.setObserverMode(true);
    final last = _session.messages.lastOrNull;
    _state.exitUndoUserStep = true;
    _state.exitUndoMessage = (_session.messages.length > before && last != null && !last.isUser && last.sender != 'System') ? last : null;
    _state.exitUndoOfferName = name;
    await _d.saveChat();
    _d.notify();
    return true;
  }

  Future<bool> stepUserOnStage() async {
    if (!_h.directing() || _turn.isTurnBusy) return false;
    _guests.clearExitUndo();
    _h.setObserverMode(false);
    await _narrateUserStageBeat(
      userReturnsDirective(_d.personas.persona.name),
      _session.messages.length,
    );
    await _d.saveChat();
    _d.notify();
    return true;
  }

  Future<void> _narrateUserStageBeat(String directive, int before) async {
    final speakers = _d.send().speakers;
    speakers.discardUnavailableScenarioHold(stageBeat: true);
    if (_session.groupCharacters.every(speakers.isScenarioFacilitator)) return;
    _door.entranceDirective = directive;
    try {
      await _turn.generate(GenerationMode.normal, skipSpeakerEval: true);
    } catch (e) {
      debugPrint('[Director] stage narration failed: $e');
    } finally {
      _door.entranceDirective = null;
    }
    await dropSilentStagedTurn(before);
  }

  Future<bool> undoUserStepOut() async {
    if (!_state.exitUndoUserStep) return false;
    final goodbye = _state.exitUndoMessage;
    _guests.clearExitUndo();
    if (goodbye != null) {
      final idx = _session.messages.indexOf(goodbye);
      if (idx >= 0) {
        _d.edits().editor.deleteMessage(idx); // removes + reverts + saves
      }
    }
    _h.setObserverMode(false);
    await _d.saveChat();
    _guests.setStatus('You are back in the scene.');
    _d.notify();
    return true;
  }

  String get directorGoal => _scene.goal;

  Map<String, String> get directorWhispers => _scene.whispers;

  List<({String id, String name, String text})> get directorWhisperRows => [
    for (final c in _session.groupCharacters)
      if (_scene.whispers[_d.characterIdFor(c)] case final w?) (id: _d.characterIdFor(c), name: c.name, text: w),
  ];

  Future<void> setDirectorGoal(String text) async {
    if (_session.activeGroup == null) return;
    _scene.setGoal(text);
    await _d.saveChat();
    _d.notify();
  }

  Future<void> setDirectorWhisper(String memberId, String text) async {
    if (_session.activeGroup == null) return;
    final known = _session.groupCharacters.any((c) => _d.characterIdFor(c) == memberId);
    if (!known && text.trim().isNotEmpty) return;
    _scene.setWhisper(memberId, text);
    await _d.saveChat();
    _d.notify();
  }

  Future<bool> narrateScene(String hint) async {
    if (!_h.directing() || _turn.isTurnBusy) return false;
    final token = _session.currentSessionId;
    await _door.roster.commitPendingMemberExit();
    _guests.clearExitUndo();
    if (_door.sceneChanged(token) || !_h.directing() || _turn.isTurnBusy) {
      return false;
    }
    _door.narrating = true;
    var landed = '';
    try {
      _guests.setStatus('The narrator sets the scene…', sticky: true);
      final recent = _session.messages.length > kNarrationHistoryLines
          ? _session.messages.sublist(_session.messages.length - kNarrationHistoryLines)
          : _session.messages;
      final engine = _d.evalEngine();
      final raw = await engine.fireLLMEval(
        narrationPrompt(
          recentLines: [
            for (final m in recent)
              if (!m.isPrivateCutaway && !m.isStatusBanner && m.sender != 'System') m.toPromptHistoryLine(),
          ],
          castNames: [for (final c in _session.groupCharacters) c.name],
          hint: hint,
        ),
        label: 'narration',
      );
      if (_door.sceneChanged(token)) {
        _guests.setStatus(null);
        return true;
      }
      final beat = raw == null ? '' : cleanNarration(engine.stripThinkBlocks(raw));
      if (beat.isEmpty || !_h.directing()) {
        _guests.setStatus('⚠ The narrator had nothing to add. Try again.', isError: true);
        return true;
      }
      _guests.setStatus(null);
      _session.messages.add(narrationMessage(beat));
      await _d.saveChat();
      landed = beat;
    } catch (e) {
      debugPrint('[Director] narration failed: $e');
      _guests.setStatus('⚠ The narrator could not set the scene.', isError: true);
      return true;
    } finally {
      _door.narrating = false;
      _d.notify();
    }
    if (landed.isNotEmpty && !_door.sceneChanged(token)) {
      await _skipNarratedTime(landed, token);
      await _turn.generate(GenerationMode.normal);
    }
    return true;
  }

  Future<void> _skipNarratedTime(String beat, String? token) async {
    final scope = _d.realism();
    if (!scope.clockRunning()) return;
    final innerDays = InnerLifeDays(scope);
    final event = _session.messages.lastOrNull;
    final before = scope.time().clock;
    final skipped = await _d.graph().playerSkip().apply(beat, stale: () => _door.sceneChanged(token));
    await _d.graph().episodeCrumbs.maybeMint(before, scope.time().clock);
    if (_door.sceneChanged(token)) return;
    if (skipped >= kLongSkipMinutes) LongSkipSettle(scope).settle();
    if (event != null) innerDays.record(event);
  }

  Future<bool> bridgeLongSkip({required DateTime from, required int skipped, required ChatMessage skipLine, required String? token}) async {
    if (!_d.storage.realismSettings.timeSkipBridgeEnabled) return true;
    _guests.setStatus('The narrator fills in the time skip…', sticky: true);
    try {
      final engine = _d.evalEngine();
      final time = _d.realism().time();
      final scene = [
        for (final m in _session.messages)
          if (!m.isPrivateCutaway && !identical(m, skipLine)) m,
      ];
      final recent = scene.length > kNarrationHistoryLines ? scene.sublist(scene.length - kNarrationHistoryLines) : scene;
      final raw = await engine.fireLLMEval(
        timeSkipBridgePrompt(
          recentLines: [
            for (final m in recent)
              if (!m.isPrivateCutaway && !m.isStatusBanner && m.sender != 'System') m.toPromptHistoryLine(),
          ],
          castNames: _session.activeGroup != null ? [for (final c in _session.groupCharacters) c.name] : [?_session.activeCharacter?.name],
          userName: _d.personas.persona.name,
          skipLine: skipLine.text,
          from: '${skipMomentWords(from)} (${StoryClock.formatClock(from)})',
          to:
              '${skipMomentWords(time.clock)} '
              '(${time.displayClock})',
          minutes: skipped,
          context: _d.prompts().blocks.timeSkipBridgeContext(),
        ),
        label: 'time_skip_bridge',
      );
      if (_door.sceneChanged(token)) return false;
      final beat = raw == null ? '' : cleanNarration(engine.stripThinkBlocks(raw));
      if (beat.isEmpty) {
        debugPrint('[TimeSkip] bridge came back empty; replying without it');
        return true;
      }
      if (bridgeOverstatesSpan(beat, skipped)) {
        debugPrint(
          '[TimeSkip] bridge names a longer span than '
          '${skipSpanWords(skipped)}; replying without it',
        );
        return true;
      }
      final at = _session.messages.indexOf(skipLine);
      _session.messages.insert(at < 0 ? _session.messages.length : at, timeSkipBridgeMessage(beat));
      await _d.saveChat();
      return true;
    } catch (e) {
      debugPrint('[TimeSkip] bridge failed, replying without it: $e');
      return !_door.sceneChanged(token);
    } finally {
      if (!_door.sceneChanged(token)) _guests.setStatus(null);
      _d.notify();
    }
  }

  Future<void> dropSilentStagedTurn(int before) async {
    final last = _session.messages.lastOrNull;
    if (_session.messages.length <= before || last == null || last.isUser) {
      return;
    }
    if (last.displayText.trim().isNotEmpty) return;
    await _turn.waitForTurnToSettle();
    final idx = _session.messages.indexOf(last);
    if (idx >= 0) {
      await _d.edits().editor.deleteMessage(idx); // + reverts realism, saves
    }
  }
}
