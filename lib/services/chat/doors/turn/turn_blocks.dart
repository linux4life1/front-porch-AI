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
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/database/database.dart' show JournalMemoryData;

import 'bot_prompt.dart';

class TurnBlocks {
  TurnBlocks(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  SessionStore get _sessions => _d.doors.sessions();
  RealismGraph get _g => _d.doors.graph();
  CastDoor get _cast => _d.doors.cast();
  MediaDoor get _mediaDoor => _d.doors.media();
  PromptSource get _source => _a.source;
  PromptBlocks get _blocks => _a.blocks;
  GroupMemberSettings get _members => _d.doors.entry().members;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _observerMode => _d.doors.entry().director.observerMode;
  bool get _directing => _d.doors.entry().director.directing;
  bool get _callMode => _d.doors.controls().callMode;
  bool get _clockRunning => _d.doors.controls().clockRunning;
  String get _summary => _sessions.summary;
  int get _summaryLastIndex => _sessions.summaryLastIndex;
  String get _authorNote => _sessions.authorNote;
  ChatGenerationSettings get _sessionGenSettings => _sessions.genSettings;
  set _lastLoreOverflow(List<String> v) => _a.lastLoreOverflow = v;
  set _lastLoreTokens(int v) => _a.lastLoreTokens = v;
  set _lastLoreBudget(int v) => _a.lastLoreBudget = v;
  String? get _entranceDirective => _cast.entranceDirective;
  set _entranceDirective(String? v) => _cast.entranceDirective = v;
  DirectorScene get _directorScene => _cast.directorScene;
  SceneGuestState get _sceneGuest => _cast.guests.state;
  AwayPulseState get _awayPulse => _cast.away.state;
  NeedsPass get _needsPass => _g.needsPass;
  ToolTransportProbe get _toolProbe => _g.transport.probe;
  String get _evalBackendIdentity => _g.transport.backendIdentity;
  LorebookInjector get _lorebookInjector => _g.lore.injector;
  GrowthDesk get _growthDesk => _g.growthDesk;
  TimeService get _timeService => _g.time;
  JournalStore get _journalStore => _g.journalStore;
  String get _characterEmotion => _g.registers.emotion;
  RelationshipService get _relationshipService => _g.relationship;
  BirthdaySync get _birthdaySync => _g.birthdays;
  JournalInjection get _journalInjection => _g.journalInjection;
  bool _isLiteTurn(GenTurn t) => _a.isLiteTurn(t);
  bool _isGuestAuthoredMessage(ChatMessage m) =>
      _cast.guests.isGuestAuthoredMessage(m);
  String _getCharacterIdFromCard(CharacterCard c) => _session.characterIdFor(c);

  static bool allowsSpeechCues(GenTurn t) =>
      !t.speaksAsBot &&
      t.mode != GenerationMode.impersonate &&
      !t.facilitatesScenario;

  Future<void> assemble(GenTurn t) async {
    if (t.mode == GenerationMode.normal && !t.facilitatesScenario) {
      _needsPass.landLivedBeatBeforeReply();
    }
    final bot = t.botCard;
    final scene = t.scenarioCard;
    if (_activeGroup != null) {
      t.systemPrompt = _source.resolveGroupBase(
        bot: bot != null,
        scenario: scene != null,
      );
    } else {
      t.systemPrompt = _source.resolveOneToOneBase(
        t.speakingCharacter,
        bot: bot != null,
        scenario: scene != null,
      );
    }

    if (_source.amendmentsAllowed) {
      t.systemPrompt = _storageService.generationSettings
          .withSystemPromptAddition(t.systemPrompt);
      if (allowsSpeechCues(t)) {
        t.systemPrompt += _d.services.speechDirectionPrompt;
      }
    }
    if (scene == null && _activeGroup != null && bot == null) {
      t.systemPrompt = withGroupSceneRules(
        t.systemPrompt,
        directing: _directing,
      );
    }

    if (bot != null) {
      t.systemPrompt += '\n\n${botReplyRules(directing: _directing)}';
    }

    if (_callMode && _storageService.sttSettings.callSystemPrompt.isNotEmpty) {
      t.systemPrompt +=
          '\n\n[Voice Call Mode] ${_storageService.sttSettings.callSystemPrompt}';
    }

    final forcedLookup =
        (t.forcedWebQuery != null && t.forcedWebQuery!.isNotEmpty) ||
        (t.forcedWikiQuery != null && t.forcedWikiQuery!.isNotEmpty);
    if (scene == null &&
        (forcedLookup ||
            (_mediaDoor.lookupsActive &&
                t.directUserSend &&
                !t.autonomous &&
                t.mode != GenerationMode.continue_))) {
      t.toolRulesBlock += bot == null
          ? '\n$kSearchCharacterLine\n'
          : '\nUse relevant information from any enabled web or wiki lookup. '
                'Tell the user if the results leave the answer uncertain.\n';
    }
    if (bot == null && scene == null) {
      t.userToolCards = loadUserToolCards(_storageService.toolsDir);
    }
    if (shouldAdvertiseUserTools(
      hasCards: t.userToolCards.isNotEmpty,
      directUserSend: t.directUserSend,
      continueMode: t.mode == GenerationMode.continue_,
      toolsUnsupported: _toolProbe.isXmlOnly(_evalBackendIdentity),
      autonomousMode: t.autonomous,
    )) {
      t.toolRulesBlock += '\n$kUserToolCharacterLine\n';
    }

    final loreInjection = _lorebookInjector.buildInjection(
      sessionSeed: _session.currentSessionId ?? '',
      contextSize: _sessionGenSettings.resolveContextSize(_storageService),
    );
    _lastLoreOverflow = loreInjection.overflowDropped;
    _lastLoreTokens = loreInjection.approxTokens;
    _lastLoreBudget = loreInjection.budgetTokens;
    debugPrint(
      '[Lorebook] injected for ${t.speakingCharacter.name}: '
      '${loreInjection.injected.isEmpty ? 'none' : loreInjection.injected.join(', ')}',
    );
    if (loreInjection.overflowDropped.isNotEmpty) {
      debugPrint(
        '[Lorebook] ⚠ budget overflow — dropped: '
        '${loreInjection.overflowDropped.join(', ')}',
      );
    }
    t.loreBefore = loreInjection.beforeChar;
    t.loreAfter = loreInjection.afterChar;
    t.loreAnTop = loreInjection.authorNoteTop;
    t.loreAnBottom = loreInjection.authorNoteBottom;
    t.loreExTop = loreInjection.examplesTop;
    t.loreExBottom = loreInjection.examplesBottom;
    t.loreDepth = loreInjection.depthEntries;

    if (_activeGroup != null) {
      t.personaBlock = buildGroupRosterLine(
        memberNames: [for (final ch in _groupCharacters) ch.name],
        userName: t.userName,
        observerMode: _observerMode,
        visitorNames: {
          for (final ch in _groupCharacters)
            if (ch.isLite) ch.name,
        },
      );
    } else {
      t.personaBlock = bot == null
          ? "${t.speakingCharacter.name}'s Persona: ${_growthDesk.resolvedCardPersonality(t.speakingCharacter, t.userName)}"
          : '';
    }
    final view = t.speakerHistory;
    final viewMessages =
        view?.visibleMessages ?? (_activeGroup == null ? _session.messages : _session.messages.where((m) => !m.isPrivateCutaway).toList());
    if (scene != null) {
      t.personaBlock = [
        _activeGroup == null ? '' : t.personaBlock,
        scene.guidance,
      ].where((text) => text.isNotEmpty).join("\n");
    } else {
      t.growthBlock = _growthDesk.resolvedGrowthBlock(
        t.speakingCharacter,
        t.userName,
        citationsVisible: view == null ? null : view.citationsVisible,
      );
    }

    t.userPersonaBlock = _directing
        ? ''
        : await _blocks.userPersonaBlock(
            t.userName,
            guideAddress: scene == null,
          );

    final String rawScenario;
    if (_activeGroup != null) {
      final explicit = _activeGroup!.scenario;
      rawScenario = explicit.isNotEmpty
          ? explicit
          : (scene?.setting ?? _source.sharedGroupScenario);
    } else {
      rawScenario = bot == null
          ? (scene?.setting ??
                _growthDesk.effectiveScenario(t.speakingCharacter))
          : '';
    }
    t.scenario = rawScenario;
    if (_activeGroup == null && scene == null && _isLiteTurn(t)) {
      t.scenario = '';
    }

    t.suffix = "";

    if (t.mode == GenerationMode.normal && scene == null) {
      t.suffix = bot != null
          ? botReplyCue(directing: _directing)
          : '\n${t.speakingCharacter.name}:';
    } else if (t.mode == GenerationMode.impersonate) {
      t.suffix = "\n${t.userName}:";
    } else if (t.mode == GenerationMode.continue_) {
      t.suffix = "";
    }

    if (scene != null) {
      t.mesExampleBlock = scene.examples;
    } else if (bot != null) {
      t.mesExampleBlock = bot.examples;
    } else if (_activeGroup != null) {
      t.mesExampleBlock = '';
    } else if (t.speakingCharacter.mesExample.isNotEmpty) {
      t.mesExampleBlock = '${t.speakingCharacter.mesExample}\n';
    }

    if (_activeGroup != null && bot != null) {
      t.postHistoryBlock = _blocks.botGroupPostHistory(t.speakingCharacter);
    } else if (_activeGroup == null &&
        t.speakingCharacter.postHistoryInstructions.isNotEmpty) {
      t.postHistoryBlock = '${t.speakingCharacter.postHistoryInstructions}\n';
    }

    if (_source.amendmentsAllowed) {
      t.postHistoryBlock = _storageService.generationSettings
          .withPostHistoryAddition(t.postHistoryBlock);
    }

    if (_authorNote.isNotEmpty) {
      t.authorNoteBlock = _blocks.authorNoteBlock();
    }

    if (_activeGroup != null) {
      t.authorNoteBlock += _blocks.groupAuthorNoteBlock(t.speakingCharacter);
    }

    if (_entranceDirective != null) {
      t.authorNoteBlock += '[${_entranceDirective!}]\n';
      _entranceDirective = null;
    }

    if (_directing) {
      t.authorNoteBlock += _directorScene.promptBlock(
        speakerId: _getCharacterIdFromCard(t.speakingCharacter),
        speakerName: t.speakingCharacter.name,
      );
    }

    if (_activeGroup == null) {
      final hostName = _session.activeCharacter?.name ?? 'the main character';
      if (t.guestSpeaker != null) {
        var latestUser = '';
        var latestHost = '';
        for (final m in _session.messages.reversed) {
          if (m.sender == 'System') continue;
          if (m.isUser) {
            latestUser = m.promptText.trim();
            break;
          }
          if (latestHost.isEmpty && !_isGuestAuthoredMessage(m)) {
            latestHost = m.displayText.trim();
          }
        }
        t.authorNoteBlock += buildGuestTurnNote(
          guestName: t.guestSpeaker!.name,
          hostName: hostName,
          userName: t.userName,
          latestUserText: latestUser,
          latestHostText: latestHost,
        );
      } else if (scene != null && _sceneGuest.cards.isNotEmpty) {
        final roster = buildGroupRosterLine(
          memberNames: [for (final guest in _sceneGuest.cards) guest.name],
          userName: '',
        );
        if (roster.isNotEmpty) t.authorNoteBlock += '$roster\n';
      } else if (_sceneGuest.cards.isNotEmpty) {
        final names = _sceneGuest.cards.map((g) => g.name).join(', ');
        t.authorNoteBlock +=
            '[Also present in the scene: $names — each is a separate '
            'character played by another actor, replying in their own '
            'separate messages. Do NOT write any dialogue, actions, or inner '
            'thoughts for them — not a single line. If earlier messages '
            'above included lines spoken by these characters, that has '
            'ended: from now on they speak only for themselves. Stay '
            'entirely as $hostName; you may have $hostName notice or react '
            'to them, but never put words or actions on them. If ${t.userName} '
            'just addressed one of them, reply only with $hostName\'s own '
            'brief reaction and leave the answer to that character.]\n';
      }
      if (t.guestSpeaker == null && _sceneGuest.pendingDeparture != null) {
        final departure = _sceneGuest.pendingDeparture!;
        t.authorNoteBlock += scene == null
            ? '[$departure leaves the scene; write them exiting naturally.]\n'
            : '[$departure leaves the scene.]\n';
        _sceneGuest.pendingDeparture = null;
      }
    }

    if (_activeGroup != null &&
        _awayPulse.consumingReturnSpeak &&
        AwayPulse.shouldInjectReturnSpeakHint(
          forcedByAtMention: _awayPulse.pendingReturnForcedByAt,
        )) {
      t.authorNoteBlock +=
          '${AwayPulse.returnSpeakHint(t.speakingCharacter.name)}\n';
    }

    if (bot != null) {
      t.speakerCardBlock = _blocks.botSpeakerCard(t.speakingCharacter, bot);
    } else if (_activeGroup != null && scene != null) {
      t.speakerCardBlock = _members.getSystemPromptForGroupCharacter(
        t.speakingCharacter,
      );
    } else if (_activeGroup != null) {
      t.speakerCardBlock = _blocks.groupSpeakerCard(
        t.speakingCharacter,
        userName: t.userName,
      );
    }

    // A shared recap can contain facts from any row before its cursor.
    // Suppress it when the speaker missed a contributing row or the
    // complete source prefix is unavailable.
    final recapVisible =
        view == null ||
        (_sessions.history.basePosition == 0 &&
            _summaryLastIndex > 0 &&
            _summaryLastIndex <= _session.messages.length &&
            _session.messages.take(_summaryLastIndex).every(view.isVisible));

    t.summaryBlock = recapBlockForTurn(
      recap: view != null && view.recap.isNotEmpty ? view.recap : (recapVisible ? _summary : ''),
      journalEnabled: _storageService.memorySettings.journalEnabled,
      isGuest: t.guestSpeaker != null || t.speakingCharacter.isLite,
      asOf: _clockRunning
          ? recapAsOf(
              messages: _session.messages,
              cursor: _summaryLastIndex,
              startDate: _timeService.startDate,
              currentDay: _timeService.dayCount,
            )
          : null,
    );

    if (!_isLiteTurn(t) && _session.currentSessionId != null) {
      final speakerId = _getCharacterIdFromCard(t.speakingCharacter);
      final allCards = speakerId.isEmpty
          ? const <JournalMemoryData>[]
          : [
              for (final c in await _journalStore.cardsFor(
                _session.currentSessionId!,
                speakerId,
              ))
                cooledForStoryDay(c, _timeService.dayCount),
            ];
      if (view != null) _g.promiseDebt.refreshPromptLedger(view, allCards);
      final cards = view == null
          ? allCards
          : [
              for (final c in allCards)
                if (view.citationsVisible(c.sourceMessageIds, c.metadata)) c,
            ];
      t.journalCoverLines = const [];
      t.ragHotJournalLine =
          JournalPhysics.topHotJournalLine(cards, _characterEmotion) ?? '';
      t.ragQuery = composeRagQuery(
        emotion: _characterEmotion,
        fixation: _relationshipService.activeFixation,
        hotJournalLine: t.ragHotJournalLine,
        lastWords: lastWordsFromMessages(viewMessages),
      );
    }

    if (_storageService.memorySettings.journalEnabled &&
        !_isLiteTurn(t) &&
        _session.currentSessionId != null) {
      await _birthdaySync.ensure();
      final journal = await _journalInjection.buildJournalBlock(
        characterId: _getCharacterIdFromCard(t.speakingCharacter),
        characterName: t.speakingCharacter.name,
        userName: t.userName,
        queryText: t.ragQuery,
        lastWords: lastSpokenLineFromMessages(viewMessages),
        messageCount: _session.messages.length,
        cardVisible: view == null
            ? null
            : (c) => view.citationsVisible(c.sourceMessageIds, c.metadata),
      );
      t.journalBlock = journal.text;
      t.expandedJournalPositions = journal.expandedPositions;
      if (journal.text.isNotEmpty) {
        t.journalCoverLines = journal.injectedContents;
      }
    }
  }
}
