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

import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';

import 'package:front_porch_ai/services/chat/doors/entry/group_start_seeds.dart';
import 'session_store.dart';
import '../entry/group_member_starts_away.dart';

class NewChatOpener {
  NewChatOpener(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  SessionShellHooks get _h => _d.hooks;
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  CastDoor get _cast => _s.cast();
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();
  ChaosModeService get _chaosModeService => _s.chaos();
  LorebookScanner get _lorebookScanner => _s.lorebook();
  ExpressionService get _expressionService => _s.expression();
  MacroResolver get _macroResolver => _s.macros;
  AppDatabase get _db => _s.db();

  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);
  set _bbChatSwitch(bool on) => _s.controls().setChatBb(on);

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  set _needsSimEnabled(bool on) => _s.controls().needsSimEnabled = on;

  String _debugScalars() => 'arousal=${_nsfwService.arousalLevel}, fixation=${_relationshipService.activeFixation}/${_relationshipService.fixationLifespan}';

  Future<void> open({String? personaId}) async {
    if (_session.activeCharacter == null && _activeGroup == null) return;
    _store.today.clearTodayPointer();

    await _store.save();
    await _s.personas.setActivePersona(personaId ?? _s.personas.defaultPersonaId);

    _cast.idle.cancelIdleTimer();
    _cast.idle.hasCompletedExchange = false;
    _cast.away.state.reset();

    debugPrint('[startNewChat] START: ${_debugScalars()}');

    await _store.prep.refreshCharacterForNewChat();

    debugPrint('[Chat] 🟡 startNewChat: clearing messages (had ${_session.messages.length})');
    await _cast.greetings.invalidateGreetingEval();
    await _store.prep.resetNewChatTranscript();

    if (_session.activeCharacter != null && _activeGroup == null) {
      final extSeed = _session.activeCharacter!.frontPorchExtensions ?? FrontPorchExtensions();

      _realismChatSwitch = extSeed.realismEnabled || _s.storage.realismSettings.realismDefault;
      _bbChatSwitch = extSeed.boonsBogiesChoice ?? true; // ruling 18
      _relationshipService.resetForFreshChat();
      _relationshipService.seedFromCardV2OrExt(shortTermBond: extSeed.shortTermBond, longTermBond: extSeed.longTermBond, trustLevel: extSeed.trustLevel);
      _expressionService.resetForFreshChat();
      _lorebookScanner.resetLorebookTriggerState();
      _timeService.seedFromV2OrExt(
        dayCount: extSeed.dayCount.clamp(1, 9999),
        timeOfDay: extSeed.timeOfDay,
        storyStartDate: extSeed.storyStartDate,
        storyStartTime: extSeed.storyStartTime,
      );
      _s.graph().applySeededPassageOfTime();
      _s.mood().seed(extSeed.characterEmotion, extSeed.emotionIntensity);
      _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: extSeed.afterglowEnabled);
      _chaosModeService.seedFromGroupOrExt(extSeed.chaosModeEnabled || _s.storage.realismSettings.chaosModeDefault, false);
      _needsSimEnabled = _s.needsPass().seedNeedsSim(extSeed.needsSimChoice);
      _s.controls().setChatPockets(extSeed.pocketsEnabled);
      _s.controls().chatEnjoysLowHygiene = extSeed.enjoysLowHygiene;
      if (_needsSimEnabled) {
        _needsSimulation.initializeFreshWithDefaults(NeedsSimulation.baselinesFromExtensions(extSeed));
      } else {
        _needsSimulation.clearVector();
      }
      _needsSimulation.resetBuffers();
      _s.graph().hostPockets = null;

      debugPrint('[startNewChat] Resetting runtime arousal/fixation + transients for fresh chat (was: ${_debugScalars()})');
      _nsfwService.resetRuntimeArousalAndCooldown();
      debugPrint('[startNewChat] After reset: ${_debugScalars()}');

      _s.objectives().writer.importAuthoredTask(extSeed);
    } else {
      if (_activeGroup == null && _session.messages.isNotEmpty) {
      } else {
        _relationshipService.resetForFreshChat();
        _expressionService.resetForFreshChat();
        _timeService.resetForFreshChat();
        if (_activeGroup != null) {
          _scope.groups.afterglowOn = groupAfterglowIn(_activeGroup!.defaultMemberRealismState);
          final timeSeed = parseGroupTimeSeedOf(_activeGroup!);
          if (timeSeed != null) {
            _timeService.seedFromV2OrExt(
              dayCount: timeSeed.dayCount,
              timeOfDay: timeSeed.timeOfDay,
              storyStartDate: timeSeed.storyStartDate,
              storyStartTime: timeSeed.storyStartTime,
            );
            _s.graph().applySeededPassageOfTime();
          }
        }
        _nsfwService.resetForFreshChat();
        _lorebookScanner.resetLorebookTriggerState();

        _needsSimEnabled = false;
        _s.controls().chatEnjoysLowHygiene = false;
        _needsSimulation.clearVector();
        _needsSimulation.resetBuffers();
        _s.graph().hostPockets = null;
        if (_activeGroup != null) {
          _h.resetDirectorModeToDefault();
          _scope.groups.members = groupStartMembers(_activeGroup!, _groupCharacters, _session.characterIdFor);
          await _h.rekeyGroupStores();
          _store.groupConfig.seedNewChatDefaults(_activeGroup!);
          seedMemberStartsAway(_groupCharacters, _scope.groups, idOf: _h.characterIdFor);
          _needsSimEnabled =
              _s.storage.realismSettings.needsSimDefault &&
              _scope.groups.members.values.any((state) {
                final n = state.needs;
                return n != null && n.isNotEmpty;
              });
          if (_needsSimEnabled) {
            _needsSimulation.initializeFreshWithDefaults(const {
              'hunger': 80,
              'bladder': 80,
              'energy': 80,
              'social': 80,
              'fun': 80,
              'hygiene': 80,
              'comfort': 80,
            });
          }
          _chaosModeService.seedFromGroupOrExt(_activeGroup!.chaosModeEnabled || _s.storage.realismSettings.chaosModeDefault, _activeGroup!.chaosNsfwEnabled);
        }
        _s.objectives().resetForChatSwitch();
        _store.summaryPaused = false;
        _store.isSummaryGenerating = false;
        _s.graph().growthPassRunning = false;
      }
    }

    _s.graph().seedGroupPocketsSwitches();
    _s.graph().seedPocketsFromCards();

    _s.graph().growthPassRunning = false;
    _s.growthStore().invalidate();

    await _placeOpeningGreeting();

    _session.currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    _store.computeAbsenceGap(const []); // fresh session — no real-world gap (Living Time §2)
    await _store.forker.seedChatWorldsForNewSession();
    await _s.media().seedWikiForNewSession();

    _store.themeOverrides = ChatThemeOverrides();
    try {
      final lastThemeJson = await _db.getLastSessionThemeOverrides(characterId: _session.activeCharacter?.dbId, groupId: _activeGroup?.id);
      if (lastThemeJson != null) {
        _store.themeOverrides = ChatThemeOverrides.fromJsonString(lastThemeJson);
      }
    } catch (_) {
      _store.themeOverrides = ChatThemeOverrides();
    }
    debugPrint('[startNewChat] BEFORE SAVE: ${_debugScalars()}');
    await _store.save();
    debugPrint('[startNewChat] AFTER SAVE: ${_debugScalars()}');
    await _s.graph().growthDesk.refreshCache();
    _d.notify();

    if (_activeGroup == null &&
        _store.genSettings.soloScenario == null &&
        _session.messages.isNotEmpty && _session.activeCharacter!.frontPorchExtensions == null) {
      _cast.baseline.greetingEvalPending = true;
      if (_s.controls().realismEnabled) {
        _cast.baseline.runPostGreetingEval();
      }
    }
  }

  Future<void> _placeOpeningGreeting() async {
    final greetings = _cast.greetings;
    if (_activeGroup != null && _groupCharacters.isNotEmpty) {
      String greetingText;
      String greetingSender;
      String? greetingCharId;

      if (!greetingFirstMesEmpty(_activeGroup!.firstMessage)) {
        greetingText = _macroResolver.resolve(_activeGroup!.firstMessage, MacroContext(userName: _s.personas.persona.name), section: 'greeting');
        greetingSender = _activeGroup!.name;
        greetingCharId = null;
      } else {
        final first = _groupCharacters.first;
        greetingText = greetings.memberOpeningGreetingText(first);
        greetingSender = first.name;
        greetingCharId = _h.characterIdFor(first);
      }

      if (greetingText.isNotEmpty) {
        _session.messages.add(ChatMessage(
          text: greetingText,
          sender: greetingSender,
          isUser: false,
          characterId: greetingCharId,
          metadata: botOpeningMetadata(_store.genSettings.groupBots[greetingCharId]) ??
                castGreeting(_store.genSettings.groupScenarios[greetingCharId], _groupCharacters.firstOrNull, _s.personas.persona.name),
        ));
        _lorebookScanner.scanLatest();
        _s.clockWriter().writeSlotClock(_session.messages.isEmpty ? null : _session.messages.first, kind: SlotClockWrite.seed);
        if (!greetingFirstMesEmpty(_activeGroup!.firstMessage)) {
          await greetings.applyGroupCustomGreetingSeed(0);
        } else {
          await greetings.applyGreetingOpeningSeed(card: _groupCharacters.first, index: 0);
        }
      }
      _session.groupManager?.resetTurnState();
    } else if (_session.activeCharacter != null) {
      final opening = _session.activeCharacter!.allGreetings;
      if (opening.isNotEmpty) {
        _session.messages.add(
          ChatMessage(
            text: greetings.buildFirstMessage(_session.activeCharacter!, greetingText: opening.first),
            sender: _session.activeCharacter!.name,
            metadata: botOpeningMetadata(_store.genSettings.soloBot) ??
                castGreeting(_store.genSettings.soloScenario, _session.activeCharacter, _s.personas.persona.name),
            isUser: false,
          ),
        );
        _lorebookScanner.scanLatest();
        _s.clockWriter().writeSlotClock(_session.messages.isEmpty ? null : _session.messages.first, kind: SlotClockWrite.seed);
        if (_session.activeCharacter!.firstMessage.trim().isEmpty) {
          await greetings.applyGreetingOpeningSeed(card: _session.activeCharacter!, index: 0);
        }
      }
    }
  }
}
