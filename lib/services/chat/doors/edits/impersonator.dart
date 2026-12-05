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
import 'package:front_porch_ai/services/chat/doors/edits/edit_deps.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class Impersonator {
  Impersonator(this._d);

  final EditDeps _d;

  ChatSessionState get _session => _d.session;
  EditServices get _s => _d.services;
  PromptAssembler get _p => _d.prompts();
  ChatGenerationSettings get _genSettings => _d.sessions().genSettings;
  StorageService get _storage => _s.storage();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _observerMode => _session.groupManager?.observerMode ?? false;
  bool get _directing => _activeGroup != null && _observerMode;

  Future<void> impersonateUser({
    String prefix = '', required Function(String accumulated) onToken,
  }) async {
    if ((_session.activeCharacter == null && _activeGroup == null) ||
        _d.engine().isTurnBusy || _d.cast.guestBusy()) {
      return;
    }
    if (await _d.engine().entry.abortIfBackendDown()) return;

    _d.engine().progress.isGenerating = true;
    _d.engine().progress.generationPhase = GenerationPhase.impersonating;
    _d.engine().progress.cancelRequested = false;
    _d.notify();

    try {
      final userName = _s.personas().persona.name;

      CharacterCard speakingCharacter;
      if (_activeGroup != null) {
        speakingCharacter =
            _impersonateGroupSpeaker() ?? _d.send().speakers.pickPresentGroupSpeaker();
      } else {
        speakingCharacter = _session.activeCharacter!;
      }

      final facilitator = _p.scenarioFor(speakingCharacter);
      String systemPrompt;
      if (facilitator != null) {
        systemPrompt =
            'Draft only what the player might choose to say or do next.';
      } else if (_activeGroup != null) {
        systemPrompt = _p.source.groupBasePrompt;
      } else {
        systemPrompt = _p.source.resolveOneToOneBase(speakingCharacter);
      }

      if (facilitator == null && _p.source.amendmentsAllowed) {
        systemPrompt = _storage.generationSettings.withSystemPromptAddition(
          systemPrompt,
        );
      }
      if (facilitator == null && _activeGroup != null) {
        systemPrompt = withGroupSceneRules(systemPrompt, directing: _directing);
      }
      final directorNote = _activeGroup != null && _directing;

      final loreInjection = _s.graph().lore.injector.buildInjection(
        sessionSeed: _session.currentSessionId ?? '', contextSize: _genSettings.resolveContextSize(_storage),
      );
      String loreBefore = loreInjection.beforeChar;
      String loreAfter = loreInjection.afterChar;
      String loreAnTop = loreInjection.authorNoteTop;
      String loreAnBottom = loreInjection.authorNoteBottom;
      String loreExTop = loreInjection.examplesTop;
      String loreExBottom = loreInjection.examplesBottom;
      List<LoreDepthEntry> loreDepth = loreInjection.depthEntries;

      String personaBlock;
      if (_activeGroup != null) {
        personaBlock = buildGroupRosterLine(
          memberNames: [for (final ch in _groupCharacters) ch.name], userName: userName, observerMode: _observerMode, visitorNames: {
            for (final ch in _groupCharacters)
              if (ch.isLite) ch.name,
          },
        );
      } else if (facilitator != null) {
        personaBlock = '';
      } else {
        personaBlock =
            "${speakingCharacter.name}'s Persona: ${_s.graph().growthDesk.resolvedCardPersonality(speakingCharacter, userName)}";
      }
      final growthBlock = facilitator == null
          ? _s.graph().growthDesk.resolvedGrowthBlock(
              speakingCharacter, userName,
            )
          : '';

      final userPersonaBlock = _directing
          ? '' : await _p.blocks.userPersonaBlock(userName);

      String rawScenario = '';
      if (_activeGroup != null) {
        rawScenario = _activeGroup!.scenario.isNotEmpty
            ? _activeGroup!.scenario : (_groupCharacters.firstOrNull?.scenario ?? '');
      } else {
        rawScenario = _s.graph().growthDesk.effectiveScenario(
          speakingCharacter,
        );
      }
      String scenario = _activeGroup?.scenario.isNotEmpty == true
          ? rawScenario : facilitator?.setting ?? rawScenario;

      String history = _p.history.buildChatHistory();

      final suffix = directorNote
          ? impersonateDirectorSuffix(prefix: prefix) : impersonateSuffix(userName: userName, prefix: prefix);
      const mesExampleBlock = '';
      var postHistoryBlock = _p.source.amendmentsAllowed
          ? _storage.generationSettings.withPostHistoryAddition('') : '';

      String authorNoteBlock = '';
      if (_d.sessions().authorNote.isNotEmpty) {
        authorNoteBlock = _p.blocks.authorNoteBlock();
      }

      final macroCtx = _p.macroContext(speakingCharacter, scenario: scenario);
      systemPrompt = _s.macroResolver().resolve(
        systemPrompt, macroCtx, section: 'systemPrompt',
      );
      String loreMacro(String s) => s.isEmpty
          ? s : _s.macroResolver().resolve(s, macroCtx, section: 'lore');
      loreBefore = loreMacro(loreBefore);
      loreAfter = loreMacro(loreAfter);
      loreAnTop = loreMacro(loreAnTop);
      loreAnBottom = loreMacro(loreAnBottom);
      loreExTop = loreMacro(loreExTop);
      loreExBottom = loreMacro(loreExBottom);
      loreDepth = [
        for (final d in loreDepth)
          LoreDepthEntry(
            depth: d.depth, role: d.role, content: loreMacro(d.content),
          ),
      ];
      final loreDepthJoined = loreDepth.map((d) => d.content).join('\n');
      scenario = _s.macroResolver().resolve(
        scenario, macroCtx, section: 'scenario',
      );
      postHistoryBlock = _s.macroResolver().resolve(
        postHistoryBlock, macroCtx, section: 'postHistory',
      );
      if (authorNoteBlock.isNotEmpty) {
        authorNoteBlock = _s.macroResolver().resolve(
          authorNoteBlock, macroCtx, section: 'authorNote',
        );
      }
      final identity = directorNote
          ? impersonateDirectorBlock(userName: userName) : impersonateIdentityBlock(
              userName: userName, characterName: speakingCharacter.name,
            );
      final cardFrame = directorNote
          ? '' : _activeGroup != null ? impersonateGroupFrame(
              userName: userName, characterName: speakingCharacter.name,
            )
          : impersonateCardFrame(
              userName: userName, characterName: speakingCharacter.name,
            );
      final prefixRule = directorNote
          ? impersonateDirectorPrefixRule(prefix: prefix) : impersonatePrefixRule(
              userName: userName, characterName: speakingCharacter.name, prefix: prefix,
            );
      systemPrompt = '$identity$cardFrame$systemPrompt';

      final plan = PromptPlan();
      plan.add(id: 'system', inSystem: true, text: '$systemPrompt\n');
      plan.add(id: 'persona', inSystem: true, text: '$personaBlock\n');
      plan.add(id: 'user_persona', inSystem: true, text: userPersonaBlock);
      plan.add(id: 'examples', inSystem: true, text: mesExampleBlock);
      plan.add(id: 'start', text: '<START>\n');
      plan.add(id: 'history', text: '', counted: false);
      final afterHistory = openOwnLines([
        loreBefore, growthBlock, loreAfter, ScenarioFade.wrapScenario(
          scenario, ScenarioFade.strengthForUserMessageCount(
            _session.messages.where((m) => m.isUser).length,
          ),
        ), loreExTop, loreExBottom, postHistoryBlock, loreAnTop, authorNoteBlock, loreAnBottom,
      ]);
      plan.add(id: 'lore.before', text: afterHistory[0]);
      plan.add(id: 'growth', text: afterHistory[1]);
      plan.add(id: 'lore.after', text: afterHistory[2]);
      plan.add(id: 'scenario', text: afterHistory[3]);
      plan.add(id: 'lore.ex_top', text: afterHistory[4]);
      plan.add(id: 'lore.ex_bottom', text: afterHistory[5]);
      plan.add(id: 'post_history', text: afterHistory[6]);
      plan.add(id: 'lore.an_top', text: afterHistory[7]);
      plan.add(id: 'author_note', text: afterHistory[8]);
      plan.add(id: 'lore.an_bottom', text: afterHistory[9]);
      plan.add(id: 'lore.depth', text: loreDepthJoined, rendered: false);
      plan.add(id: 'impersonate', text: prefixRule);
      plan.add(id: 'suffix', text: suffix);
      final fixedTokens = await _p.countTokens(plan.fixedCountText);
      final contextBudget = _genSettings.resolveContextSize(_storage);
      final generationReserve = _genSettings.resolveMaxLength(_storage) + 50;
      final historyBudget = contextBudget - fixedTokens - generationReserve;

      if (historyBudget > 0) {
        history = await _p.historyWithin(historyBudget, loreDepth);
      } else if (_session.messages.isNotEmpty) {
        history = _p.history.overflowContinuityHistory().history;
      }

      plan.section('history').text = history;
      final chatSystemPrompt = plan.systemText;
      final prompt = plan.userText;

      final g = _genSettings;
      final stopList = buildPrioritizedStops(
        configured: g.resolveStopSequences(_storage), userName: userName, impersonating: true, characterNames: _activeGroup != null
            ? _groupCharacters.map((c) => c.name).toList() : [_session.activeCharacter!.name],
      );

      final genParams = GenerationParams(
        prompt: prompt, systemPrompt: chatSystemPrompt, maxLength: g.resolveMaxLength(_storage), minLength: g.resolveMinLength(_storage), minP: g.resolveMinP(_storage), topP: g.resolveTopP(_storage),
        topK: g.resolveTopK(_storage), dryMultiplier: g.resolveDryMultiplier(_storage), temperature: g.resolveTemperature(_storage), repeatPenalty: g.resolveRepeatPenalty(_storage),
        repPenTokens: g.resolveRepeatPenaltyTokens(_storage), dynatempRange: g.resolveDynamicTempEnabled(_storage)
            ? g.resolveDynamicTempRange(_storage) : null,
        xtcThreshold: g.resolveXtcThreshold(_storage), xtcProbability: g.resolveXtcProbability(_storage), stopSequences: stopList, reasoningEnabled: false,
        reasoningEffort: g.resolveReasoningEffort(_storage), bannedPhrases: g.resolveBannedPhrases(_storage).isNotEmpty
            ? g.resolveBannedPhrases(_storage) : null,
        kvChat: _session.currentSessionId, stillWant: () => !_d.engine().progress.cancelRequested,
      );

      final stream = _d.services.lanes.mouthGenerateStream(genParams);
      String accumulated = prefix;
      bool inThinkBlock = false;

      await for (final token in stream) {
        if (_d.engine().progress.cancelRequested) break;
        if (token.contains('<think>')) {
          inThinkBlock = true;
          continue;
        }
        if (token.contains('</think>')) {
          inThinkBlock = false;
          continue;
        }
        if (inThinkBlock) continue;
        accumulated += token;
        final trimmed = trimAtFirstStop(accumulated, stopList);
        if (trimmed != accumulated) {
          accumulated = trimmed;
          onToken(accumulated);
          break;
        }
        onToken(accumulated);
      }

      if (_genSettings.resolveOutputSanitizerEnabled(_storage)) {
        final rules = _genSettings.resolveOutputSanitizerRules(_storage);
        final sanitized = sanitizeOutput(accumulated, rules);
        if (sanitized != accumulated) {
          accumulated = sanitized;
          onToken(sanitized);
        }
      }
      if (directorNote) {
        final note = closeDirectorNote(accumulated, prefix: prefix);
        if (note != accumulated) onToken(note);
      }
    } catch (e) {
      debugPrint('[Chat] Impersonate error: $e');
    } finally {
      _d.engine().progress.isGenerating = false;
      _d.engine().progress.generationPhase = GenerationPhase.idle;
      _d.notify();
    }
  }

  CharacterCard? _impersonateGroupSpeaker() {
    for (var i = _session.messages.length - 1; i >= 0; i--) {
      final message = _session.messages[i];
      if (message.isUser || message.isStatusBanner) continue;
      if (message.sender == 'System' || message.characterId == '__director__') {
        continue;
      }
      final card = resolveGroupSpeakerForMessage(_groupCharacters, message);
      if (card != null) return card;
    }
    return null;
  }
}
