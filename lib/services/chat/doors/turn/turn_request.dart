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
import 'scenario_prompt.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/bot_prompt.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class TurnRequest {
  TurnRequest(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  LlmLanes get _lanes => _d.services.lanes;
  SessionStore get _sessions => _d.doors.sessions();
  RealismGraph get _g => _d.doors.graph();
  MediaDoor get _mediaDoor => _d.doors.media();
  PromptHistory get _transcript => _a.history;
  ContextBudgetStore get _contextBudget => _a.budget.store;
  ChatGenerationSettings get _sessionGenSettings => _sessions.genSettings;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _callMode => _d.doors.controls().callMode;
  String? get _pendingIdleCue => _d.doors.cast().idle.pendingIdleCue;
  ToolTransportProbe get _toolProbe => _g.transport.probe;
  String get _evalBackendIdentity => _g.transport.backendIdentity;
  String? get _callEvalModelOriginal => _a.callSwap.parkedOriginal;
  set _callEvalModelOriginal(String? v) => _a.callSwap.parkedOriginal = v;

  Future<void> dispatch(GenTurn t) async {
    t.scenarioCallReply = t.facilitatesScenario && _callMode;

    final idleCue = _pendingIdleCue;
    if (idleCue != null && !t.speaksAsBot && !t.facilitatesScenario) {
      t.suffix = '\n${t.speakingCharacter.name}: *';
    }

    t.plan.section('history').text = t.history;
    t.plan.section('latest_turn').text = t.latestTurn.isEmpty ? '' : '\n${t.latestTurn}';
    t.plan.section('memories').text = t.memoriesBlock;
    t.plan.section('idle_cue').text = idleCue == null || t.facilitatesScenario
        ? ''
        : '\n${t.speaksAsBot ? botIdleCue : idleCue}';
    t.plan.section('suffix').text = t.suffix;

    final chatSystemPrompt = t.plan.systemText;
    final prompt = t.plan.userText;

    Future<bool> recordRequest({
      String? instruction,
      bool Function()? stillWant,
    }) async {
      final sentTokens = await _transcript.countTokens(
        t.facilitatesScenario
            ? [
                chatSystemPrompt,
                prompt,
                if (t.scenarioContinueSeed case final seed?) ...[
                  seed,
                  instruction ?? scenarioContinueRequest(seed),
                ] else
                  ?instruction,
              ].join('\n')
            : t.plan.sectionTexts().values.join(),
      );
      if (stillWant?.call() == false ||
          (t.facilitatesScenario &&
              sentTokens +
                      _sessionGenSettings.resolveMaxLength(_storageService) +
                      50 >
                  _a.contextSize)) {
        return false;
      }
      if (instruction != null) {
        if (t.continuesScenario) {
          t.plan.section('scenario_continue_request').text = instruction;
        } else {
          t.plan.add(
            id: 'scenario_reply_retry',
            label: 'Scenario retry instructions',
            text: instruction,
            rendered: false,
          );
        }
      }
      _contextBudget.recordLastSend(
      budgetMap: scaleBudgetRows(t.plan.budgetEstimates(), sentTokens),
      sectionMap: t.plan.sectionTexts(),
      contextLimit: _a.contextSize,
      droppedMessages: t.droppedMessages,
    );
      return true;
    }

    if (!await recordRequest()) {
      throw Exception(
        'The Scenario and latest turn exceed the model context. Shorten the '
        'latest message or Scenario instructions, or increase Context Size.',
      );
    }
    final g2 = t.g2 = _sessionGenSettings;

    String? continueSpeakerName;
    if (t.mode == GenerationMode.continue_ && _session.messages.isNotEmpty && !_session.messages.last.isUser) {
      continueSpeakerName = _session.messages.last.sender;
    }

    List<String> stopCharacterNames;
    if (_activeGroup != null) {
      final names = _groupCharacters.map((c) => c.name).toList();
      var idx = _groupCharacters.indexWhere((c) => identical(c, t.speakingCharacter));
      if (idx < 0) idx = names.indexOf(t.speakingCharacter.name);
      stopCharacterNames = idx >= 0 ? [...names.sublist(idx + 1), ...names.sublist(0, idx + 1)] : names;
    } else {
      stopCharacterNames = [_session.activeCharacter!.name];
    }

    final stopList = t.stopList = t.facilitatesScenario
        ? scenarioStops(g2.resolveStopSequences(_storageService))
        : t.speaksAsBot
        ? g2
              .resolveStopSequences(_storageService)
              .where(
                (stop) =>
                    stop.isNotEmpty &&
                    !GenerationSettings.kDefaultStopSequences.contains(stop),
              )
              .toSet()
              .toList()
        : buildPrioritizedStops(
      configured: g2.resolveStopSequences(_storageService),
      userName: _userPersonaService.persona.name,
      impersonating: t.mode == GenerationMode.impersonate,
      characterNames: stopCharacterNames,
      continueSpeakerName: continueSpeakerName,
    );

    final llmService = _lanes.mouth;
    final sideLaneLlm = _lanes.sideLane;

    if (_callEvalModelOriginal != null) {
      t.originalModelName = _callEvalModelOriginal;
      _callEvalModelOriginal = null;
    } else if (_callMode && _storageService.sttSettings.callModelName.isNotEmpty && _llmProvider != null && !_llmProvider!.isLocal) {
      t.originalModelName = _llmProvider!.openRouterService.modelName;
      _llmProvider!.openRouterService.configure(modelName: _storageService.sttSettings.callModelName);
    }

    final turnImages = await _mediaDoor.buildTurnImages(t.mode);

    GenerationParams paramsOf(
      String p, {
      String? systemPrompt,
      bool? reasoningEnabled,
      int? reasoningMaxTokens,
      String? continueInstruction,
      bool Function()? stillWant,
    }) {
      final callOrContinue = _callMode || t.mode == GenerationMode.continue_ || _a.tokenAlts.isSeeded(t);
      return GenerationParams(
        prompt: scenarioContinueTextPrompt(
          p,
          t.scenarioContinueSeed,
          instruction: continueInstruction,
        ),
        systemPrompt: systemPrompt ?? chatSystemPrompt,
        maxLength: g2.resolveMaxLength(_storageService),
        minLength: g2.resolveMinLength(_storageService),
        minP: g2.resolveMinP(_storageService),
        topP: g2.resolveTopP(_storageService),
        topK: g2.resolveTopK(_storageService),
        dryMultiplier: g2.resolveDryMultiplier(_storageService),
        temperature: g2.resolveTemperature(_storageService),
        repeatPenalty: g2.resolveRepeatPenalty(_storageService),
        repPenTokens: g2.resolveRepeatPenaltyTokens(_storageService),
        dynatempRange: g2.resolveDynamicTempEnabled(_storageService) ? g2.resolveDynamicTempRange(_storageService) : null,
        xtcThreshold: g2.resolveXtcThreshold(_storageService),
        xtcProbability: g2.resolveXtcProbability(_storageService),
        stopSequences: stopList,
        reasoningEnabled:
            reasoningEnabled ??
            (callOrContinue
                ? false
                : (_llmProvider != null && !_llmProvider!.isLocal)
                ? reasoningEffortThinkingOn(_llmProvider!.openRouterService.modelName, g2.resolveReasoningEnabled(_storageService))
                : g2.resolveReasoningEnabled(_storageService)),
        reasoningEffort: g2.resolveReasoningEffort(_storageService),
        reasoningMaxTokens: reasoningMaxTokens ?? (callOrContinue ? 0 : null),
        bannedPhrases: g2.resolveBannedPhrases(_storageService).isNotEmpty ? g2.resolveBannedPhrases(_storageService) : null,
        images: turnImages,
        kvChat: _session.currentSessionId,
        stillWant: stillWant ?? () => !_d.doors.turn().progress.cancelRequested,
        chatMessages:
            scenarioContinueMessages(
              p,
              t.scenarioContinueSeed,
              instruction: continueInstruction,
            ) ??
            _a.tokenAlts.seededMessages(t, p),
        onLogprobs: _a.tokenAlts.logprobsSink(t),
      );
    }

    var genParams = paramsOf(prompt);

    final globalDefault = _storageService.webSearchSettings.webSearchDefault;
    final xmlOnly = _toolProbe.isXmlOnly(_evalBackendIdentity);
    final includeSearch =
        !t.facilitatesScenario &&
        t.forcedWebQuery == null &&
        shouldAdvertiseWebSearch(
          globalDefault: globalDefault,
          directUserSend: t.directUserSend,
          continueMode: t.mode == GenerationMode.continue_,
          toolsUnsupported: xmlOnly,
          autonomousMode: t.autonomous,
        );
    final userCards = t.userToolCards;
    final includeUser =
        !t.facilitatesScenario &&
        shouldAdvertiseUserTools(
      hasCards: userCards.isNotEmpty,
      directUserSend: t.directUserSend,
      continueMode: t.mode == GenerationMode.continue_,
      toolsUnsupported: xmlOnly,
      autonomousMode: t.autonomous,
    );
    final includeWiki =
        !t.facilitatesScenario &&
        t.forcedWikiQuery == null &&
        shouldAdvertiseWikiSearch(
          wikiUrl: _mediaDoor.wikiBaseUrl,
          directUserSend: t.directUserSend,
          continueMode: t.mode == GenerationMode.continue_,
          toolsUnsupported: xmlOnly,
          autonomousMode: t.autonomous,
        );
    debugPrint(
      '[WebSearch] gate advertise=$includeSearch global=$globalDefault '
      'directUserSend=${t.directUserSend} '
      'continue=${t.mode == GenerationMode.continue_} '
      'autonomous=${t.autonomous} xmlOnly=$xmlOnly '
      'backend=${llmService.backendName}',
    );
    debugPrint(
      '[Tools] gate advertise=$includeUser cards=${userCards.length} '
      'continue=${t.mode == GenerationMode.continue_} '
      'autonomous=${t.autonomous} xmlOnly=$xmlOnly',
    );
    final catalog = buildToolCatalog(
      inProcess: [if (includeSearch) inProcessWebSearchTool(), if (includeWiki) inProcessWikiSearchTool(), if (includeWiki) inProcessWikiPageTool()],
      userCards: [
        if (includeUser)
          for (final c in userCards) c.toCatalogTool(),
      ],
    );
    final scraps = <String>[];
    if (catalog.tools.isNotEmpty) {
      final jobs = catalogDoorbellJobs(
        mouth: genParams,
        catalog: catalog,
        lastUserMessage: _latestUserLineForDoorbell(),
        wikiWindow: wikiWindowFromMessages(_session.messages),
      );
      if (jobs.isNotEmpty) {
        await _lanes.withWorkerLane(() async {
          for (final job in jobs) {
            final round = await runCatalogRound(
              llm: sideLaneLlm,
              params: job.params,
              catalog: job.catalog,
              search: _mediaDoor.webSearchService,
              wiki: _mediaDoor.wikiSearchService,
              backendIdentity: _evalBackendIdentity,
              bot: t.speaksAsBot,
            );
            t.recordLookupReceipts(
              search: round.searchReceipt,
              wiki: round.wikiReceipt,
            );
            if (round.toolReceipt != null) {
              t.toolReceipt = round.toolReceipt;
            }
            final injection = round.injection;
            if (injection != null && injection.isNotEmpty) {
              scraps.add(injection);
            }
          }
        });
      }
    }
    if (t.facilitatesScenario &&
        (t.forcedWebQuery != null || t.forcedWikiQuery != null)) {
      _mediaDoor.announceLookupForce(scenarioLookupUnavailable);
    }
    final forced = t.facilitatesScenario
        ? null
        : await _mediaDoor.runForcedLookup(webQuery: t.forcedWebQuery, wikiQuery: t.forcedWikiQuery, bot: t.speaksAsBot);
    if (forced != null) {
      final injection = forced.injection;
      if (injection != null && injection.isNotEmpty) scraps.add(injection);
      t.recordLookupReceipts(
        search: forced.searchReceipt,
        wiki: forced.wikiReceipt,
      );
    }
    final joined = collateCatalogInjections(scraps);
    if (joined != null && joined.isNotEmpty) {
      t.plan.section('web_search').text = joined;
      genParams = paramsOf(t.plan.userText);
      debugPrint('[Tools] dispatch inject+stream (in-character reply)');
    } else if (catalog.tools.isNotEmpty) {
      debugPrint('[Tools] dispatch no tool result — stream in-character reply');
    }
    await _llmProvider?.waitForWorkerLaneIdle(pinSpeech: true);
    t.stream = llmService.generateStream(genParams);
    _d.doors.turn().enterPrefill(t, prompt);
    if (t.facilitatesScenario) {
      t.startScenarioRetry = (stillWant) async {
        final seed = t.scenarioContinueSeed;
        final instruction = seed == null
            ? scenarioReplyRetryRequest
            : scenarioContinueRetryRequest(seed);
        if (!await recordRequest(
          instruction: instruction,
          stillWant: stillWant,
        )) {
          return false;
        }
        final progress = _d.doors.turn().progress;
        progress.tokensGenerated = 0;
        progress.generationProgress = 0;
        t.perfPoller?.cancel();
        _a.tokenAlts.discardDraft(t);
        final retryPrompt = seed == null ? '$prompt\n[$instruction]' : prompt;
        t.stream = llmService.generateStream(
          paramsOf(
            retryPrompt,
            continueInstruction: instruction,
            stillWant: stillWant,
          ),
        );
        _d.doors.turn().enterPrefill(t, retryPrompt);
        return true;
      };
    }
  }

  String _latestUserLineForDoorbell() {
    for (var i = _session.messages.length - 1; i >= 0; i--) {
      if (!_session.messages[i].isUser) continue;
      return _session.messages[i].promptText.trim();
    }
    return '';
  }
}
