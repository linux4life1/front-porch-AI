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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_defaults.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

const kBackendDownNotice =
    'Backend is not running. Start it in Settings → Backend, '
    "or enable 'Auto-start on chat open'.";

class TurnEntry {
  TurnEntry(this._e);

  final TurnEngine _e;

  ChatCommandHandler? _commandHandlerCache;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  EntryDoor get _entry => _d.doors.entry();
  SessionStore get _sessions => _d.doors.sessions();
  CastDoor get _cast => _d.doors.cast();
  PromptAssembler get _prompts => _d.doors.prompts();
  MediaDoor get _media => _d.doors.media();
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  String _getCharacterIdFromCard(CharacterCard card) => _session.characterIdFor(card);

  GroupChat? get _activeGroup => _session.activeGroup;
  Future<void> _addGuestWithStatus({
    required String displayName,
    CharacterCard? existing,
    Future<GuestMintResult> Function(void Function(String step) onStatus)? mint,
  }) => _cast.guests.addGuestWithStatus(displayName: displayName, existing: existing, mint: mint);
  AfterglowPass get _afterglow => _g.afterglow;
  set _consecutiveAutoResponses(int v) => _cast.idle.consecutiveAutoResponses = v;
  bool get _directing => _entry.director.directing;
  String get _evalBackendIdentity => _g.transport.backendIdentity;
  ExpressionService get _expressionService => _g.expression;
  FireToolEval get _fireToolEval => _g.transport.fireToolEval;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  GroupChatRepository? get _groupChatRepository => _entry.groupRepository;
  bool _isGuestAuthoredMessage(ChatMessage m) => _cast.guests.isGuestAuthoredMessage(m);
  Future<GuestMintResult> _mintSceneGuest(String name, String concept, {void Function(String step)? onStatus}) =>
      _cast.joins.mintSceneGuest(name, concept, onStatus: onStatus);
  void _releaseHeldAway(CharacterCard card) => _cast.away.releaseHeldAway(card);
  Future<void> _resolveSceneGuestCards() => _cast.guests.resolveSceneGuestCards();
  Future<void> _saveChat({bool replaceAll = false}) => _sessions.save(replaceAll: replaceAll);
  bool _sceneChanged(String? token) => _cast.sceneChanged(token);
  SceneGuestState get _sceneGuest => _cast.guests.state;
  CharacterCard? _sceneGuestForMessage(ChatMessage m) => _cast.guests.sceneGuestForMessage(m);
  void _setGuestStatus(String? msg, {bool isError = false, bool sticky = false}) => _cast.guests.setStatus(msg, isError: isError, sticky: sticky);
  ToolTransportProbe get _toolProbe => _g.transport.probe;

  Future<bool> abortIfBackendDown() async {
    if (_llmProvider?.hasManagedProcess != true || _storageService.backendSettings.autostartOnChatOpen || _llmProvider?.hasAnyManagedProcessRunning == true) {
      return false;
    }
    if (_session.messages.isEmpty || _session.messages.last.text != kBackendDownNotice) {
      _session.messages.add(statusBannerMessage(kBackendDownNotice));
      _d.notify();
    }
    return true;
  }

  Future<({CharacterCard? guest, CharacterCard? force})?> admitTurn(GenerationMode mode, CharacterCard? guestSpeaker, CharacterCard? forceSpeaker) async {
    var admitted = false;
    try {
      if (await abortIfBackendDown()) return null;
      if (mode == GenerationMode.continue_ && _session.messages.isNotEmpty) {
        final last = _session.messages.last;
        guestSpeaker ??= _sceneGuestForMessage(last);
        if (guestSpeaker == null && _isGuestAuthoredMessage(last)) {
          _setGuestStatus('Can’t continue "${last.sender}" — they have left the scene.', isError: true);
          return null;
        }
        if (guestSpeaker == null && _activeGroup != null) {
          forceSpeaker ??= _e.replay.resolveGroupSpeakerForMessage(last);
          if (forceSpeaker != null &&
              _storageService.memorySettings.groupPresenceContextEnabled &&
              !_cast.memory.speakerVisibility(forceSpeaker).last) {
            _setGuestStatus('Restore the hidden reply before continuing it.', isError: true);
            return null;
          }
          if (forceSpeaker == null) {
            _setGuestStatus('Can’t continue "${last.sender}" — who said it is ambiguous.', isError: true);
            return null;
          }
        }
      }
      admitted = true;
      return (guest: guestSpeaker, force: forceSpeaker);
    } finally {
      if (!admitted) {
        _p.tokenBroadcast.add('__ERROR__');
        _p.sentenceBroadcast.add('__DONE__');
        _p.isGenerating = false;
        _d.notify();
      }
    }
  }

  Future<bool> refuseScenarioTurn(GenTurn t, bool explicitlyPicked) async {
    final groupUnavailable =
        _activeGroup != null &&
        (_directing || _entry.director.observerMode || !explicitlyPicked);
    if (!t.facilitatesScenario || (!t.autonomous && !groupUnavailable)) {
      return false;
    }
    _p.isGenerating = false;
    _p.generationPhase = GenerationPhase.idle;
    _p.tokenBroadcast.add('__DONE__');
    _p.sentenceBroadcast.add('__DONE__');
    if (!t.autonomous && !_directing) {
      _setGuestStatus(
        'Address the Scenario facilitator by name in player mode.',
        isError: true,
      );
    }
    await _saveChat();
    _d.notify();
    return true;
  }

  /// A facilitator, Scene Guest or soft member has no speaker simulation.
  bool isLiteTurn(GenTurn t) => _prompts.isLiteTurn(t);

  void tickRefractoryAfterClock(GenTurn t) =>
      _afterglow.tickAfterClock(t.mode, speakerIdOf: () => isLiteTurn(t) ? null : _getCharacterIdFromCard(t.speakingCharacter), reply: () => t.streamTarget);

  ChatCommandHandler commandHandler() {
    return _commandHandlerCache ??= ChatCommandHandler(
      setExpression: (label) => _expressionService.setManualExpression(label),
      activeCharacterIsSet: () => _session.activeCharacter != null && _activeGroup == null,
      getSceneGuestCards: () => _sceneGuest.cards,
      setPendingGuestDeparture: (name) => _sceneGuest.pendingDeparture = name,
      onSystemMessage: (message) => _setGuestStatus(message, isError: message.startsWith('⚠')),
      generatePrimaryTurn: () => _e.generate(GenerationMode.normal),
      createGuest: (name, concept) => _addGuestWithStatus(
        displayName: name,
        mint: (onStatus) => _mintSceneGuest(name, concept, onStatus: onStatus),
      ),
      exitGuest: (guest) async {
        _sceneGuest.ids.remove(guest.dbId);
        await _resolveSceneGuestCards();
        await _saveChat();
      },
      getJoinableCharacters: () => _cast.joins.joinableGuestCharacters,
      joinGuest: _cast.joins.joinSceneGuest,
      joinFull: _cast.joins.joinFull,
      promoteScene: _cast.joins.promoteSceneToFull,
      requestGuestPicker: (filter, full) {
        _sceneGuest.pendingPickerFilter = filter;
        _sceneGuest.pendingPickerFull = full;
        _d.notify();
      },
      runCastScan: runCastDetectionNow,
      speakGuest: _cast.guests.speakGuestNow,
      getHostCharacter: () => _session.activeCharacter,
      isTurnBusy: () => _e.isTurnBusy || _sceneGuest.busy,
      armExitUndo: _cast.guests.armExitUndo,
      getGroupMembers: () => _activeGroup != null ? _groupCharacters : const <CharacterCard>[],
      getGroupJoinableCharacters: () => _cast.joins.joinableGroupCharacters,
      removeGroupMember: (member) async {
        final repo = _groupChatRepository;
        if (repo == null) return false;
        if (!_cast.roster.canRemoveCastMember) {
          _setGuestStatus(kDirectorCastFloorNote, isError: true);
          return true; // answered: the floor note says why
        }
        return _cast.roster.exitGroupMember(member, repo);
      },
      speakGroupMember: (member) async {
        if (_activeGroup == null) return;
        if (_e.isTurnBusy) {
          _setGuestStatus('Busy — try again in a moment.', isError: true);
          return;
        }
        final speakers = _d.doors.send().speakers;
        if (speakers.rejectUnavailableScenarioSpeaker(member)) return;
        _releaseHeldAway(member);
        _session.groupManager?.setNextSpeaker(member);
        final tipBefore = _session.messages.lastOrNull;
        // A manual hold has been released above. An active work shift
        // remains in force even for a bare address or /speak.
        if (_storageService.memorySettings.groupPresenceContextEnabled && speakers.groupSpeakerSkips(member)) {
          await _e.generate(GenerationMode.normal, scheduledGroupTurn: true);
        } else {
          await _e.generate(GenerationMode.normal, forceSpeaker: member);
        }
        final tip = _session.messages.lastOrNull;
        final said = tip == null || identical(tip, tipBefore) || tip.isUser ? null : _e.replay.resolveGroupSpeakerForMessage(tip);
        final spoke = said != null && _getCharacterIdFromCard(said) == _getCharacterIdFromCard(member);
        if (spoke) {
          _session.groupManager?.clearForcedSpeaker();
          _session.groupManager?.advanceAfterRegeneration(member);
        }
      },
      isGroupTurnOrderRandom: () => _entry.members.isGroupTurnOrderRandom,
      setGroupTurnOrder: (random, customOrder) => _entry.members.setGroupTurnOrder(random, customOrder),
      configureAfk: (enabled, maxMessages, intervalSeconds) {
        final gen = _storageService.generationSettings;
        if (!enabled) {
          gen.setDynamicResponses(false);
          _cast.idle.pauseDynamicResponses();
          return (enabled: false, maxMessages: gen.dynamicResponseMaxMessages, intervalSeconds: gen.dynamicResponseInterval);
        }
        if (intervalSeconds != null) {
          gen.setDynamicResponseInterval(intervalSeconds);
        }
        if (maxMessages != null) gen.setDynamicResponseMaxMessages(maxMessages);
        gen.setDynamicResponses(true);
        _consecutiveAutoResponses = 0;
        _cast.idle.resumeDynamicResponses();
        return (enabled: true, maxMessages: gen.dynamicResponseMaxMessages, intervalSeconds: gen.dynamicResponseInterval);
      },
      generateImage: (args) => _media.runImageCommand(args),
      director: DirectorCommands(
        isGroup: () => _activeGroup != null,
        hasSceneGuests: () => _sceneGuest.cards.isNotEmpty,
        isDirecting: () => _directing,
        promoteSceneToGroup: _cast.joins.promoteSceneToFull,
        stepUserOffStage: _cast.stage.stepUserOffStage,
        stepUserOnStage: _cast.stage.stepUserOnStage,
        getCast: () => _groupCharacters,
        setWhisper: (member, text) => _cast.stage.setDirectorWhisper(_getCharacterIdFromCard(member), text),
        setGoal: _cast.stage.setDirectorGoal,
        narrate: _cast.stage.narrateScene,
        onSystemMessage: (m) => _setGuestStatus(m, isError: m.startsWith('⚠')),
      ),
    );
  }

  SceneGuestDirector sceneGuestDirector() {
    return _sceneGuest.director ??= SceneGuestDirector(
      getSceneGuestCards: () => _sceneGuest.cards,
      generateGuestTurn: _cast.guests.generateGuestTurn,
      getLatestAssistantText: () {
        for (final m in _session.messages.reversed) {
          if (!m.isUser && m.sender != 'System') return m.displayText;
        }
        return '';
      },
      fireGateEval: (prompt) => _g.transport.fireLLMEval(prompt, repeatPenalty: kScalarEvalRepeatPenalty, label: 'guest_gate'),
      stripThinkBlocks: stripEvalThinkBlocks,
      extractJsonBool: evalJsonBool,
      getHostName: () => _session.activeCharacter?.name ?? 'the character',
      isEnabled: () => _cast.guests.autoChimeEnabled,
    );
  }

  CastDetector castDetector() {
    return _sceneGuest.castDetector ??= CastDetector(
      fireToolEval: _fireToolEval,
      probe: _toolProbe,
      getBackendIdentity: () => _evalBackendIdentity,
      getRecentPrimaryTexts: () {
        final out = <String>[];
        for (final m in _session.messages.reversed) {
          if (!m.isPrivateCutaway && !m.isUser && m.sender != 'System' && !_isGuestAuthoredMessage(m)) {
            out.add(m.displayText);
          }
          if (out.length >= 6) break;
        }
        return out.reversed.toList();
      },
      fireLLMEval: (prompt) => _g.transport.fireLLMEval(prompt, repeatPenalty: kScalarEvalRepeatPenalty, label: 'cast'),
      stripThinkBlocks: stripEvalThinkBlocks,
      getHostName: () => _session.activeCharacter?.name ?? _entry.director.nextCharacter?.name ?? _groupCharacters.firstOrNull?.name ?? '',
      getUserName: () => _userPersonaService.persona.name,
      getSceneGuestNames: () => [..._sceneGuest.cards.map((g) => g.name), ..._groupCharacters.map((c) => c.name)],
      getOfferedOrIgnoredNames: () => _sceneGuest.offeredOrIgnoredNames,
    );
  }

  void maybeRunPeriodicEvals() {
    _maybeRunCastDetection();
  }

  void _maybeRunCastDetection() {
    if (!_storageService.realismSettings.sceneGuestDetectionEnabled) return;
    if (_session.activeCharacter == null && _activeGroup == null) return;
    if (_sceneGuest.pendingDetection != null) return; // one offer at a time

    _sceneGuest.turnsSinceCastScan++;
    if (_sceneGuest.turnsSinceCastScan < kCastScanInterval) return;
    _sceneGuest.turnsSinceCastScan = 0;

    _performCastScan();
  }

  Future<bool> runCastDetectionNow() async {
    if (_session.activeCharacter == null && _activeGroup == null) return false;
    if (_sceneGuest.pendingDetection != null) return false;
    _sceneGuest.turnsSinceCastScan = 0;
    await _resolveSceneGuestCards();
    _sceneGuest.offeredOrIgnoredNames.clear();
    final detected = await _performCastScan();
    return detected != null;
  }

  Future<DetectedCharacter?> _performCastScan() async {
    final token = _session.currentSessionId; // the scan is slow; the chat may switch
    final detected = await castDetector().detect();
    if (detected == null) return null;
    if (_sceneChanged(token)) return null;
    if (_sceneGuest.pendingDetection != null) return null;
    _sceneGuest.offeredOrIgnoredNames.add(detected.name.trim().toLowerCase());
    _sceneGuest.pendingDetection = detected;
    _d.notify();
    return detected;
  }
}
