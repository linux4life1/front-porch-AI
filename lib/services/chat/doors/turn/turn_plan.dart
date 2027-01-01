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

import 'package:front_porch_ai/models/models.dart';
import 'scenario_prompt.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

const List<String> kStateZoneSectionIds = ['summary', 'journal', 'objectives', 'world', 'realism', 'catastrophe'];

class TurnPlan {
  TurnPlan(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  WorldRepository get _worldRepository => _d.services.worlds;
  SessionStore get _sessions => _d.doors.sessions();
  RealismGraph get _g => _d.doors.graph();
  MacroResolver get _macroResolver => _a.macros;
  PromptHistory get _transcript => _a.history;
  SessionHistoryWindow get _history => _sessions.history;
  ChatGenerationSettings get _sessionGenSettings => _sessions.genSettings;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _observerMode => _d.doors.entry().director.observerMode;
  ChatPlaceSlots get _chatPlaceSlots => _g.places.slots;
  ChaosInjection get _chaosInjection => _g.chaosInjection;
  InventoryInjection get _inventoryInjection => _g.inventoryInjection;
  PorchMemoryImportService get _porchMemoryImport => _g.porchImport;
  AuthorNoteBuilder get _authorNoteBuilder => _g.authorNotes;
  NeedsSimulation get _needsSimulation => _g.needs;
  bool _isLiteTurn(GenTurn t) => _a.isLiteTurn(t);
  String _getCharacterIdFromCard(CharacterCard c) => _session.characterIdFor(c);

  // Run after any memory retrieval has fitted the final history window.
  void addInnerCue(GenTurn t) {
    if (t.mode != GenerationMode.normal ||
        t.facilitatesScenario ||
        t.guestSpeaker != null ||
        !t.hasRoomForInnerCue ||
        _g.registers.pending?['innerLifeBefore'] == null ||
        _g.mood.inner.cue == null ||
        !_g.mood.enabled ||
        _isLiteTurn(t)) {
      return;
    }
    final section = t.plan.section('realism');
    final withCue = _g.realismStateInjection.withInnerLife(section.text);
    t.innerLifeCueSent = section.rendered && withCue != section.text;
    section.text = withCue;
  }

  Future<void> build(GenTurn t) async {
    _a.tokenAlts.applyRegenSeed(t);
    ChatMessage? _continuePoppedMessage;
    if (t.mode == GenerationMode.continue_ && _session.messages.isNotEmpty) {
      final reply = t.continuesScenario
          ? _session.messages.last
          : (_continuePoppedMessage = _session.messages.removeLast());
      final partial = reply.promptText;
      final safeUser = t.userName.replaceAll(RegExp(r'[\n\r\[\]]'), ' ').trim();
      final ruleUser = safeUser.isEmpty ? 'the user' : safeUser;
      if (t.facilitatesScenario) {
        t.scenarioContinueSeed = partial.trimRight();
        // Only the prompt excludes the reply. The editor can still find
        // the live message while prompt token counts are being awaited.
        t.scenarioContinueHistory = _session.messages.sublist(
          0,
          _session.messages.length - 1,
        );
        t.scenarioContinueTarget = (
          reply: reply,
          text: reply.text,
          visible: reply.displayText,
          revision: reply.editRevision,
        );
      } else if (t.speaksAsBot) {
        t.suffix =
            '\n[Continue the exact reply below in the Bot’s voice. '
            'Add only the continuation, without a speaker label.]\n'
            '${padContinuePartial(partial)}';
      } else if (_activeGroup != null) {
        final speaker = t.speakingCharacter.name;
        t.suffix =
            groupContinueRule(
              speakerName: speaker,
              others: groupTurnOthers(
                otherMemberNames: [
                  for (final ch in _groupCharacters)
                    if (ch.name != speaker) ch.name,
                ],
                userName: t.userName,
                observerMode: _observerMode,
              ),
            ) +
            padContinuePartial(partial);
      } else {
        t.suffix =
            "\n[CRITICAL RULE: The text below is an incomplete response from the *current speaker only*. You MUST ONLY generate more text that continues *this exact response* in the speaker's voice, style, and perspective. NEVER write any dialogue, actions, thoughts, narration, or descriptions for $ruleUser or from $ruleUser's point of view. NEVER add new speaker labels or switch characters. Only append to the text below. Stop if it would require $ruleUser content.]\n" +
            padContinuePartial(partial);
      }
    }

    final scene = t.scenarioCard;
    var macroCtx = scene == null
        ? _a.blocks.macroContext(
            t.speakingCharacter,
            scenario: _activeGroup == null && t.speaksAsBot ? null : t.scenario,
            bot: t.botCard,
            citationsVisible: t.speakerHistory?.citationsVisible,
          )
        : null;
    final rawSetting = t.scenario;
    String resolve(String text, {required String section}) => scene == null
        ? _macroResolver.resolve(text, macroCtx!, section: section)
        : resolveScenarioText(
            text,
            scene,
            cardName: t.speakingCharacter.name,
            playerName: t.userName,
            setting: rawSetting,
          );
    if (scene != null) {
      t.personaBlock = resolve(t.personaBlock, section: 'persona');
    t.speakerCardBlock = resolve(t.speakerCardBlock, section: 'speaker');
    }
    t.systemPrompt = resolve(t.systemPrompt, section: 'systemPrompt');
    String loreMacro(String s) => s.isEmpty ? s : resolve(s, section: 'lore');
    t.loreBefore = loreMacro(t.loreBefore);
    t.loreAfter = loreMacro(t.loreAfter);
    t.loreAnTop = loreMacro(t.loreAnTop);
    t.loreAnBottom = loreMacro(t.loreAnBottom);
    t.loreExTop = loreMacro(t.loreExTop);
    t.loreExBottom = loreMacro(t.loreExBottom);
    t.loreDepth = [for (final d in t.loreDepth) LoreDepthEntry(depth: d.depth, role: d.role, content: loreMacro(d.content))];
    final loreDepthJoined = t.loreDepth.map((d) => d.content).join('\n');
    final hasSharedBotSetting = t.speaksAsBot && t.scenario.trim().isNotEmpty;
    t.scenario = resolve(t.scenario, section: 'scenario');
    if (t.speaksAsBot) {
      if (hasSharedBotSetting) macroCtx = macroCtx!.withScenario(t.scenario.trim());
      t.speakerCardBlock = resolve(t.speakerCardBlock, section: 'speaker');
    }
    if ((scene != null || _activeGroup == null || t.speaksAsBot) && t.mesExampleBlock.isNotEmpty) {
      t.mesExampleBlock = resolve(t.mesExampleBlock, section: 'mesExample');
    }
    if (t.postHistoryBlock.isNotEmpty) {
      t.postHistoryBlock = resolve(t.postHistoryBlock, section: 'postHistory');
    }
    if (t.authorNoteBlock.isNotEmpty) {
      t.authorNoteBlock = resolve(t.authorNoteBlock, section: 'authorNote');
    }

    try {
      final history = t.scenarioContinueHistory;
      t.history = _transcript.buildChatHistory(depthLore: t.loreDepth,
        transcript: history,
        speakerHistory: t.speakerHistory,
      );

      final liteTurn = _isLiteTurn(t);
      final rawRealism = liteTurn ? '' : _a.blocks.realismStateInjection();
      final realismBlock = rawRealism.isEmpty ? '' : resolve(rawRealism, section: 'realism');

      final primaryId = _chatPlaceSlots.primaryId;
      final settingChain = primaryId == null ? const <World>[] : _worldRepository.chainFor(primaryId);
      final rawWorld = buildWorldInjection(settingChain);
      final worldBlock = rawWorld.isEmpty ? '' : resolve(rawWorld, section: 'world');

      final skipOneShots =
          t.facilitatesScenario || t.mode == GenerationMode.continue_;

      final chanceTimeBlock = skipOneShots ? '' : _chaosInjection.buildChanceTimeInjection();

      final itemIntroBlock = skipOneShots ? '' : _inventoryInjection.buildItemIntroInjection();

      final porchDiaryId = _getCharacterIdFromCard(t.speakingCharacter);
      final porchSessionId = _session.currentSessionId;
      if (!skipOneShots && porchSessionId != null) {
        await _porchMemoryImport.ensureArmedForDiary(sessionId: porchSessionId, diaryCharacterId: porchDiaryId);
      }
      final porchNightRaw = skipOneShots ? '' : _porchMemoryImport.takeInjectionForDiary(porchDiaryId);
      final porchNightBlock = porchNightRaw.isEmpty ? '' : resolve(porchNightRaw, section: 'realism');

      final objectiveBlock = liteTurn ? '' : resolve(_authorNoteBuilder.buildObjectiveInjection(), section: 'objectives');

      String needsCatastropheBlock = '';
      if (!liteTurn && !skipOneShots && _needsSimulation.pendingCatastrophe != null) {
        needsCatastropheBlock = resolve(
          '[SCENE EVENT — CANON, happening this turn]\n'
          '${_needsSimulation.pendingCatastrophe}\n'
          'Open the reply with this event as it happens; do not skip it, '
          'soften it to a near-miss, or fade past it. Narrate only what this '
          'specific event makes observable, then let the scene continue from '
          'its consequences. Do NOT decide {{user}}\'s actions, words, or '
          'feelings — write only {{char}} and the surroundings.]\n',
          section: 'realism',
        );
        _needsSimulation.consumePendingCatastrophe();
      }

      _a.register.register(
        t,
        loreDepthJoined: loreDepthJoined,
        objectiveBlock: objectiveBlock,
        worldBlock: worldBlock,
        realismBlock: realismBlock,
        needsCatastropheBlock: needsCatastropheBlock,
        chanceTimeBlock: chanceTimeBlock,
        porchNightBlock: porchNightBlock,
        itemIntroBlock: itemIntroBlock,
      );

      final plan = t.plan;
      var fixedTokens = await _transcript.countTokens(plan.fixedCountText);
      final contextBudget = _sessionGenSettings.resolveContextSize(_storageService);
      final generationReserve = _sessionGenSettings.resolveMaxLength(_storageService) + 50; // +50 safety margin
      if (t.facilitatesScenario && (history ?? _session.messages).isNotEmpty) {
        final latest = _transcript
            .overflowContinuityHistory(transcript: history, speakerHistory: t.speakerHistory)
            .history;
        final latestTokens = await _transcript.countTokens(latest);
        final fixedLimit = contextBudget - generationReserve - latestTokens;
        if (fixedTokens > fixedLimit) {
          // Drop optional additions before removing any of the current beat,
          // the facilitator role, or the authored Setting.
          for (final id in [
            'examples',
            'summary',
            'journal',
            'lore.ex_top',
            'lore.ex_bottom',
            'lore.before',
            'lore.after',
            'lore.an_top',
            'lore.an_bottom',
            'lore.depth',
          ]) {
            final section = plan.section(id);
            if (section.text.isEmpty) continue;
            section.text = '';
            if (id == 'lore.depth') t.loreDepth = const [];
            fixedTokens = await _transcript.countTokens(plan.fixedCountText);
            if (fixedTokens <= fixedLimit) break;
          }
        }
      }
      t.historyBudget = contextBudget - fixedTokens - generationReserve;

      if (t.historyBudget > 0) {
        final result = await _transcript.buildChatHistoryWithBudget(t.historyBudget, depthLore: t.loreDepth, splitLatestTurn: true,
          transcript: history, speakerHistory: t.speakerHistory);
        t.useHistory(result);

        if (recapIsRedundant(dropped: t.droppedMessages, basePosition: _history.basePosition)) {
          plan.section('summary').text = '';
          if (kStateZoneSectionIds.every((id) => plan.section(id).text.isEmpty)) {
            plan.section('state_frame').text = '';
          }
        }
      }
      if (t.historyBudget <= 0 && (history ?? _session.messages).isNotEmpty) {
        final overflow = _transcript.overflowContinuityHistory(
          transcript: history,
          speakerHistory: t.speakerHistory,
        );
        t.history = '';
        t.latestTurn = overflow.history;
        t.droppedMessages = overflow.droppedCount;
      }
    } finally {
      if (_continuePoppedMessage != null) {
        _session.messages.add(_continuePoppedMessage);
      }
    }

    _a.register.stripContinue(t);
  }
}
