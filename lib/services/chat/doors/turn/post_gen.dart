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

import 'package:front_porch_ai/models/zonos_accent.dart';

import 'dart:async';

import '../../scenario_speech.dart';
import '../../scenario_turn.dart';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class PostGen {
  PostGen(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  EntryDoor get _entry => _d.doors.entry();
  SessionStore get _sessions => _d.doors.sessions();
  ControlsDoor get _controls => _d.doors.controls();
  CastDoor get _cast => _d.doors.cast();
  PromptAssembler get _prompts => _d.doors.prompts();
  ObjectivesDoor get _objectives => _d.doors.objectives();
  StorageService get _storageService => _d.services.storage;
  KoboldService get _koboldService => _d.services.kobold;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  TtsService? get _ttsService => _d.services.tts();

  GroupChat? get _activeGroup => _session.activeGroup;
  AutoChatBudget get _autoChatBudget => _entry.autoChat;
  bool _autoChatPausesAfter(ChatMessage reply) => _entry.director.autoChatPausesAfter(reply);
  bool get _autoPlayActive => _entry.director.autoPlayActive;
  Future<void> _autoPlayNext() => _entry.director.autoPlayNext();
  bool get _callMode => _controls.callMode;
  bool get _clockRunning => _controls.clockRunning;
  StoryClockWriter get _clockWriter => _g.clockWriter;
  List<LoreEntryRef> _collectLoreRefs({bool? inheritOverride}) => _g.lore.collectLoreRefs(inheritOverride: inheritOverride);
  EpisodeCrumbMinter get _episodeCrumbs => _g.episodeCrumbs;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool _isGuestAuthoredMessage(ChatMessage m) => _cast.guests.isGuestAuthoredMessage(m);
  bool _isSeeded(GenTurn t) => _prompts.tokenAlts.isSeeded(t);
  LorebookScanner get _lorebookScanner => _g.lore.scanner;
  NeedsPass get _needsPass => _g.needsPass;
  bool get _observerMode => _entry.director.observerMode;
  RealismEvals get _realismEvals => _g.evals;
  RealismScope _realismScope() => _g.scope;
  Future<void> _saveChat({bool replaceAll = false}) => _sessions.save(replaceAll: replaceAll);
  SceneGuestState get _sceneGuest => _cast.guests.state;
  void _stampTokenAlts(GenTurn t) => _prompts.tokenAlts.stamp(t);
  TimeService get _timeService => _g.time;

  void scheduleNext(ChatMessage row) {
    if (!_autoPlayActive && _autoChatBudget.turnRunning && !row.isUser) {
      _autoChatBudget.spendPaused();
    }
    if (_autoPlayActive && _observerMode && _activeGroup != null && !(!row.isUser && _autoChatPausesAfter(row))) {
      final run = _autoChatBudget.run;
      if (_ttsService != null && _ttsService!.isSpeaking) {
        _e.side.waitForTtsThenContinue(run);
      } else {
        final delayMs = (_entry.director.directorDelaySec * 1000).round();
        Future.delayed(Duration(milliseconds: delayMs), () {
          if (_autoPlayActive && !_p.isGenerating && _autoChatBudget.run == run) {
            _autoPlayNext();
          }
        });
      }
    }
  }

  Future<void> finalize(GenTurn t) async {
    _llmProvider?.endMouthSpeech();
    _p.isGenerating = false;
    _e.stops.clearPostGenAbortFlags();
    _p.cancelRequested = false;
    _p.generationProgress = 0.0;
    _p.generationPhase = GenerationPhase.idle;
    _p.prefillStartTime = null;
    _p.prefillPromptTokens = 0;
    _p.generationStartTime = null;
    t.perfPoller?.cancel();
    t.perfPoller = null;

    if (t.isLocalBackend) {
      _koboldService.fetchPerf().then((perf) {
        if (perf != null) _p.lastPerfData = perf;
      });
    }

    if (t.facilitatesScenario &&
        t.epoch == _p.generationEpoch &&
        !t.matchesScenarioDraftTarget(_session.messages.lastOrNull)) {
      await _e.stops.haltStoppedTurn(t, null);
      return;
    }

    if (t.epoch == _p.generationEpoch &&
        emptySpeechAfterPregen(accumulated: t.accumulatedResponse, isContinue: t.mode == GenerationMode.continue_ || _isSeeded(t))) {
      debugPrint('[GpuSwap] empty mouth stream after PRE-GEN attach — not success');
      t.streamTarget.text = kEmptySpeechAfterPregenNotice;
      _p.tokenBroadcast.add('__ERROR__');
      _p.sentenceBroadcast.add('__DONE__');
      await _saveChat();
      _d.notify();
      return;
    }

    final deferredScenario = t.facilitatesScenario;

    if (!deferredScenario || t.epoch != _p.generationEpoch) {
      _p.finishReplyStream();
    }
    if (!deferredScenario) _d.notify();

    if (t.epoch == _p.generationEpoch) {
      String newPart = t.accumulatedResponse;

      if (!t.facilitatesScenario &&
          (t.mode == GenerationMode.continue_ || _callMode)) {
        newPart = t.speaksAsBot ? stripThinkTags(newPart) : stripEvalThinkBlocks(newPart);
      }

      final prefix = t.mode == GenerationMode.continue_ ? closeOpenThink(t.continuePrefix) : '';
      if (t.facilitatesScenario) newPart = t.prepareScenarioReply();
      String finalResponse = t.assembleReply(prefix, newPart);

      String finishSpeech(String text) =>
          resolveMouthSpeech(text, retainThoughts: t.facilitatesScenario);

      final mouthIn = finalResponse;
      finalResponse = t.speaksAsBot ? closeOpenThink(mouthIn) : finishSpeech(mouthIn);
      final mouthParts = splitMessageForEdit(closeOpenThink(mouthIn));
      if (mouthParts.body.trim().isEmpty && mouthParts.thinking.trim().isNotEmpty) {
        final kept = finalResponse.toLowerCase().contains('<think>');
        debugPrint(
          kept
              ? '[Mouth] kept think-only dump '
                    '(${mouthParts.thinking.trim().length} chars)'
              : '[Mouth] lifted think-only (${finalResponse.length} chars)',
        );
      }

      if (!t.facilitatesScenario && t.g2.resolveOutputSanitizerEnabled(_storageService)) {
        final rules = t.g2.resolveOutputSanitizerRules(_storageService);
        final body = t.speaksAsBot ? stripThinkTags(finalResponse) : finalResponse;
        final sanitized = sanitizeOutput(body, rules);
        if (sanitized.trim().isEmpty && body.trim().isNotEmpty) {
          debugPrint(
            '[Sanitizer] rules reduced the whole reply to empty — '
            'keeping the unsanitized text.',
          );
        } else if (!t.speaksAsBot) {
          finalResponse = sanitized;
        } else if (body != sanitized) {
          final thinking = RegExp(r'<think>([\s\S]*?)</think>', caseSensitive: false)
              .allMatches(finalResponse)
              .map((match) => match.group(1)!.trim())
              .join('\n\n');
          finalResponse = joinMessageEdit(thinking: thinking, body: sanitized);
        }
      }

      final todayParsed = TodayLineTag.parse(finalResponse);
      finalResponse = todayParsed.visible;

      if (finalResponse.isNotEmpty || t.mode == GenerationMode.continue_) {
        t.streamTarget.text = finalResponse;
      }
      t.stampScenarioContinuation();
      if (t.bogeyReceipt != null && finalResponse.trim().isNotEmpty) {
        t.streamTarget.activeMetadata = {...?t.streamTarget.activeMetadata, BoonsBogies.kBogeyReceipt: t.bogeyReceipt};
      }
      if (t.continuesScenario) rememberCastPrefix(t.streamTarget, t.scenarioContinueTarget?.visible);
      if (deferredScenario) {
        if (_ttsService case final tts?) {
          ScenarioTurn(_sessions, t.streamTarget, _sceneGuest.cards).rememberVoices(tts);
        }
        _p.finishScenarioReply(
          t.streamTarget.displayText,
          t.scenarioContinueTarget?.visible ?? '',
        );
        _d.notify();
      }
      _stampTokenAlts(t);

      // The filtered snapshot predates generation. Post-reply judges
      // need the landed reply too. Continue may already own this row.
      final view = _g.turnTranscript;
      if (view != null &&
          t.epoch == _p.generationEpoch &&
          identical(_session.messages.lastOrNull, t.streamTarget) &&
          !identical(view.lastOrNull, t.streamTarget)) {
        view.add(t.streamTarget);
      }

      await _saveChat();

      final preAiTriggered = <LorebookEntry>{
        for (final ref in _collectLoreRefs(inheritOverride: true))
          if (ref.entry.isTriggered && !ref.entry.constant) ref.entry,
      };

      if (finalResponse.isNotEmpty && _session.messages.isNotEmpty && identical(_session.messages.last, t.streamTarget)) {
        _lorebookScanner.scanLatest();
      }

      _lorebookScanner.decrementLoreDepthForEntries(preAiTriggered);

      final spokenReply = t.speaksAsBot ? stripThinkTags(finalResponse) : finalResponse;
      if (!_e.entry.isLiteTurn(t)) {
        await _e.passes.run(t, t.speaksAsBot ? stripThinkTags(newPart) : newPart, spokenReply);
      }

      if (_e.entry.isLiteTurn(t)) {
        final scored = t.mode == GenerationMode.continue_ ? (_isGuestAuthoredMessage(t.streamTarget) ? '' : newPart.trim()) : spokenReply;
        if (!t.facilitatesScenario) {
          await _e.group.runLiteGroupGlancePass(t, scored);
        }
        if (t.mode == GenerationMode.continue_ || !_clockRunning) {
          _timeService.clearBodyBeat();
        }
        if (_p.postGenAbortRequested) {
          debugPrint(
            '[Clock] running=$_clockRunning '
            'source=${_timeService.clockGateSource} '
            'porchLife='
            '${_storageService.realismSettings.passageOfTimeDefault} '
            'reason=abort',
          );
          _clockWriter.abortSlotClockIfThisTurnTicked(() => t.streamTarget, isContinue: t.mode == GenerationMode.continue_);
        } else {
          await maybeAdvanceStoryClockAfterReply(t);
          if (_p.postGenAbortRequested) {
            _clockWriter.abortSlotClockIfThisTurnTicked(() => t.streamTarget, isContinue: t.mode == GenerationMode.continue_);
          } else {
            if (!t.facilitatesScenario) {
              _needsPass.wearBodiesAfterClock(t.mode, t.streamTarget);
            _e.entry.tickRefractoryAfterClock(t);
            _e.side.maybeKickDreamPrefetch();
            }
            await _saveChat();
          }
        }
      }

      if (_ttsService != null &&
          _storageService.ttsSettings.ttsEnabled &&
          _storageService.ttsSettings.ttsAutoPlay &&
          !t.streamTarget.isUser &&
          _session.messages.contains(t.streamTarget)) {
        final lastMsg = t.streamTarget;
        final msgId = 'msg_${_session.messages.indexOf(t.streamTarget)}';
        final group = _activeGroup != null ? _groupCharacters : null;
        final host = _session.activeCharacter;
        final guests = _sceneGuest.cards;
        final turn = ScenarioTurn(_sessions, lastMsg, guests);
        if (lastMsg.isScenarioProse && !turn.cast.empty) {
          unawaited(turn.play(_ttsService!, msgId));
        } else if (_storageService.ttsSettings.ttsEngine == zonosEngineId) {
          final speaker = zonosSpeakerForMessage(lastMsg, groupCast: group, host: host, sceneGuests: guests);
          _ttsService!.speakCharacter(lastMsg.displayText, voiceKey: speaker?.ttsVoice, accent: speaker?.zonosAccent, messageId: msgId);
        } else {
          final voice = ttsVoiceForMessage(lastMsg, groupCast: group, host: host, sceneGuests: guests);
          _ttsService!.speak(lastMsg.displayText, voiceKey: voice, messageId: msgId);
        }
      }

      scheduleNext(t.streamTarget);
    }

    if (t.originalModelName != null && _llmProvider != null) {
      _llmProvider!.openRouterService.configure(modelName: t.originalModelName);
    }
    unawaited(_g.milestoneSurface.check(afterReply: true));
  }

  Future<void> maybeAdvanceStoryClockAfterReply(GenTurn t) async {
    _objectives.turnOps.reply = t.streamTarget.isUser ? null : t.streamTarget;
    try {
      await _advanceStoryClockAfterReply(t);
    } finally {
      _objectives.turnOps.reply = null;
    }
  }

  Future<void> _advanceStoryClockAfterReply(GenTurn t) async {
    final porch = _storageService.realismSettings.passageOfTimeDefault;
    debugPrint(
      '[Clock] running=$_clockRunning '
      'source=${_timeService.clockGateSource} '
      'porchLife=$porch '
      'mode=${t.mode.name} abort=${_p.postGenAbortRequested}',
    );
    if (t.mode == GenerationMode.continue_) {
      if (_clockRunning) {
        final named = clockNamedInReply(t.streamTarget.text, _timeService.clock);
        if (named != null) {
          await _timeService.applyReconciledClock(named);
          _clockWriter.writeSlotClock(t.streamTarget, kind: SlotClockWrite.tick);
        }
      }
      debugPrint('[Clock] return reason=continue source=${_timeService.clockGateSource}');
      return;
    }
    if (!_clockRunning) {
      debugPrint(
        '[Clock] return reason=porch_life_off '
        'source=porch_life porchLife=$porch',
      );
      return;
    }
    final innerDays = InnerLifeDays(_realismScope());
    final before = _timeService.clock;
    final msg = t.streamTarget;
    if (!msg.isUser) {
      _clockWriter.writeSlotClock(
        msg,
        kind: SlotClockWrite.beforeOnly,
        before: StoryClock.parse(knownStoryClockBefore(msg) ?? _timeService.storyClockIso) ?? _timeService.clock,
      );
    }
    _timeService.takeReplySkipMinutes();
    final named = clockNamedInReply(msg.text, _timeService.clock);
    if (named == null) {
      await _realismEvals.evaluatePhysicalStateCall(
        timeOnly: true,
        skipTodayEval: _e.entry.isLiteTurn(t),
        sceneMovesAllowed: !_e.entry.isLiteTurn(t) && !_observerMode,
      );
    } else {
      await _timeService.applyReconciledClock(named);
      _timeService.releaseSkipOwnership();
      _clockWriter.writeSlotClock(msg, kind: SlotClockWrite.tick);
    }
    if (named == null && _e.entry.isLiteTurn(t) && _clockRunning) {
      _clockWriter.writeSlotClock(msg, kind: SlotClockWrite.tick);
    }
    if (_timeService.takeReplySkipMinutes() >= kLongSkipMinutes) {
      LongSkipSettle(_realismScope()).settle();
    }
    innerDays.record(msg);
    await _episodeCrumbs.maybeMint(before, _timeService.clock);
    debugPrint(
      '[Clock] running=$_clockRunning '
      'source=${_timeService.clockGateSource} '
      'porchLife=$porch '
      'minutes=${_timeService.clock.difference(before).inMinutes} '
      'stamped=${_timeService.bodyTimeLabel} '
      'slot=${t.streamTarget.swipeIndex}',
    );
  }
}
