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
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

import 'cutaway_turn.dart';
import 'greeting_eval_gate.dart';
import 'post_gen.dart';
import 'post_gen_group.dart';
import 'post_gen_passes.dart';
import 'post_gen_side.dart';
import 'promise_ledger.dart';
import 'regen_replay.dart';
import 'speaker_history.dart';
import 'turn_deps.dart';
import 'turn_entry.dart';
import 'turn_progress.dart';
import 'turn_stops.dart';
import 'turn_stream.dart';

export 'turn_progress.dart';
export 'turn_deps.dart';
export 'turn_entry.dart';
export 'turn_stream.dart';
export 'turn_stops.dart';
export 'post_gen.dart';
export 'post_gen_passes.dart';
export 'post_gen_group.dart';
export 'post_gen_side.dart';
export 'regen_replay.dart';
export 'promise_ledger.dart';
export 'greeting_eval_gate.dart';

int _memoryPassEpoch = 0;

class TurnEngine {
  TurnEngine(this.deps);

  final TurnDeps deps;

  late final TurnProgress progress = TurnProgress(
    deps.notify,
    busyElsewhere: () =>
        deps.doors.importer().isImporting ||
        deps.doors.cast().narrating ||
        deps.doors.send().gates.skipAsked,
  );
  late final TurnEntry entry = TurnEntry(this);
  late final TurnStream stream = TurnStream(this);
  late final TurnStops stops = TurnStops(this);
  late final PostGen postGen = PostGen(this);
  late final PostGenPasses passes = PostGenPasses(this);
  late final PostGenGroup group = PostGenGroup(this);
  late final PostGenSide side = PostGenSide(this);
  late final RegenReplay replay = RegenReplay(this);
  late final PromiseLedger promises = PromiseLedger(this);
  final GreetingEvalGate greetingEval = const GreetingEvalGate();

  bool get isTurnBusy => progress.isTurnBusy;

  int get memoryPassEpoch => _memoryPassEpoch;
  void bumpMemoryEpoch() => _memoryPassEpoch++;

  Future<void> waitForTurnToSettle() =>
      deps.doors.entry().cover.waitForTurnToSettle();

  TurnDeps get _d => deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => progress;
  RealismGraph get _g => _d.doors.graph();
  EntryDoor get _entry => _d.doors.entry();
  SessionStore get _sessions => _d.doors.sessions();
  ControlsDoor get _controls => _d.doors.controls();
  CastDoor get _cast => _d.doors.cast();
  PromptAssembler get _prompts => _d.doors.prompts();
  MediaDoor get _media => _d.doors.media();
  SendSpine get _send => _d.doors.send();
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  KoboldService get _koboldService => _d.services.kobold;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  String _getCharacterIdFromCard(CharacterCard card) =>
      _session.characterIdFor(card);

  GroupChat? get _activeGroup => _session.activeGroup;
  AwayPulseState get _awayPulse => _cast.away.state;
  StoryClockReader get _clockReader => _g.clockReader;
  bool get _clockRunning => _controls.clockRunning;
  StoryClockWriter get _clockWriter => _g.clockWriter;
  bool get _directing => _entry.director.directing;
  GroupRealismStore get _groupStore => _g.groups;
  set _isCancellingRealismEval(bool v) => _g.evalStatus.cancelling = v;
  NeedsSimulation get _needsSimulation => _g.needs;
  set _pendingRealismMetadata(Map<String, dynamic>? v) =>
      _g.registers.pending = v;
  bool get _realismActiveThisMode => _g.realismActiveThisMode;
  RealismDance get _realismDance => _g.dance;
  bool get _realismEvalCancelled => _g.evalStatus.cancelled;
  set _realismEvalCancelled(bool v) => _g.evalStatus.cancelled = v;
  Future<void> _runAwayPulse({
    required String userText,
    required bool fromUserSend,
  }) => _cast.away.runAwayPulse(userText: userText, fromUserSend: fromUserSend);
  Future<void> _saveChat({bool replaceAll = false}) =>
      _sessions.save(replaceAll: replaceAll);
  ChatGenerationSettings get _sessionGenSettings => _sessions.genSettings;
  TimeService get _timeService => _g.time;

  CharacterCard? get upcomingGroupSpeaker =>
      _send.speakers.upcomingGroupSpeaker;

  Future<void> generate(
    GenerationMode mode, {
    CharacterCard? guestSpeaker,
    CharacterCard? forceSpeaker,
    bool autonomous = false,
    bool directUserSend = false,
    bool scheduledGroupTurn = false,
    bool replayingReply = false,
    bool skipSpeakerEval = false,
    String regenCritique = '',
  }) async {
    final (forcedWeb, forcedWiki) = _media.takeForcedLookup();
    _p.isGenerating = true;
    _d.notify();
    final speakers = await entry.admitTurn(mode, guestSpeaker, forceSpeaker);
    if (speakers == null) return;
    guestSpeaker = speakers.guest;
    forceSpeaker = speakers.force;
    var settlingLeased = false;
    var privateTurn = false;
    List<ChatMessage>? speakerView;
    final epoch = ++_p.generationEpoch;
    final innerSession = _session.currentSessionId;
    _p.isGenerating = true;
    _p.generationProgress = 0.0;
    _p.tokensGenerated = 0;
    _p.maxTokens = _sessionGenSettings.resolveMaxLength(_storageService);
    _p.generationStartTime = DateTime.now();
    _p.generationPhase = GenerationPhase.preparing;
    _p.prefillStartTime = null;
    _p.lastPerfData = null;
    _p.sentenceBuffer = '';
    _d.notify();

    final t = GenTurn(
      mode: mode,
      guestSpeaker: guestSpeaker,
      epoch: epoch,
      autonomous: autonomous,
      directUserSend: directUserSend,
      forcedWebQuery: forcedWeb,
      forcedWikiQuery: forcedWiki,
    );
    t.regenCritique = regenCritique;

    try {
      final userName = _userPersonaService.persona.name;
      t.userName = userName;

      final pickedScenarioExplicitly = _send.speakers
          .wasSpeakerExplicitlyPicked(forceSpeaker);
      CharacterCard speakingCharacter;
      if (guestSpeaker != null) {
        speakingCharacter = guestSpeaker;
      } else if (_activeGroup != null) {
        if (mode == GenerationMode.normal &&
            !directUserSend &&
            forceSpeaker == null) {
          await _runAwayPulse(
            userText: _awayPulse.lastUserText,
            fromUserSend: false,
          );
        }
        if (forceSpeaker == null) {
          t.rotationBeforePick = _session.groupManager?.rotation;
        }
        speakingCharacter =
            forceSpeaker ??
            _send.speakers.pickPresentGroupSpeaker(scheduled: scheduledGroupTurn || (directUserSend && !_send.speakers.hasPresent));
      } else {
        speakingCharacter = _session.activeCharacter!;
      }
      t.speakingCharacter = speakingCharacter;
      _session.turnSpeaker = speakingCharacter;
      if (guestSpeaker == null && mode != GenerationMode.impersonate) {
        t.scenarioCard = _sessions.scenarioFor(speakingCharacter);
        if (t.scenarioCard == null) {
          t.botCard = _sessions.botFor(speakingCharacter);
        }
      }
      if (await entry.refuseScenarioTurn(t, pickedScenarioExplicitly)) return;

      if (_activeGroup != null && guestSpeaker == null && !t.facilitatesScenario) {
        final prev = mode == GenerationMode.continue_ ? _session.messages.lastOrNull : null;
        final replay = prev != null && prev.isPrivateCutaway;
        final scheduled =
            mode == GenerationMode.normal &&
            forceSpeaker == null &&
            (scheduledGroupTurn || directUserSend) &&
            !_awayPulse.consumingReturnSpeak &&
            _storageService.memorySettings.groupPresenceContextEnabled &&
            _send.speakers.groupSpeakerSkips(speakingCharacter);
        if (replay || scheduled) {
          // CutawayTurn owns its message and never creates a stream target
          // or accepts the public speaker's pending mood.
          privateTurn = true;
          final beat = replay ? AwayBeat.read(prev) : _send.speakers.scheduledBeat(speakingCharacter);
          if (beat != null) {
            t.replyLanded = await CutawayTurn(this).write(speakingCharacter, beat, original: prev, extend: replay);
          } else {
            _cast.guests.setStatus(_send.speakers.presenceSkipBanner(speakingCharacter));
            _p.tokenBroadcast.add('__DONE__');
            _p.sentenceBroadcast.add('__DONE__');
            t.rotationBeforePick = null;
          }
          _p.isGenerating = false;
          _p.cancelRequested = false;
          _p.generationPhase = GenerationPhase.idle;
          _p.generationStartTime = null;
          if (t.replyLanded && !replay) postGen.scheduleNext(_session.messages.last);
          if (!t.replyLanded && scheduledGroupTurn) _entry.director.pauseAutoPlay();
          return;
        }
      }

      if (!t.facilitatesScenario &&
          guestSpeaker == null &&
          _activeGroup != null &&
          mode != GenerationMode.continue_ &&
          forceSpeaker == null &&
          AwayPulse.shouldWriteSkipBanner(
            speakerSkips: _send.speakers.groupSpeakerSkips(speakingCharacter),
            hasUnconsumedReturn: _awayPulse.pendingReturnSpeakId != null,
          )) {
        if (_clockRunning) {
          await _timeService.applyFailureDrift(
            minutes: directUserSend
                ? StoryClock.conversationalFloorMinutes
                : StoryClock.failureDriftMinutes,
          );
          _clockWriter.writeSlotClock(
            _clockReader.visibleTipMessage(),
            kind: SlotClockWrite.tick,
          );
        }
        _session.messages.add(
          ChatMessage(
            text: _send.speakers.presenceSkipBanner(speakingCharacter),
            sender: 'System',
            isUser: false,
          ),
        );
        debugPrint(
          '[Presence] skip-turn ${speakingCharacter.name} — banner, no reply',
        );
        t.rotationBeforePick = null; // the skip is that member's turn
        _p.isGenerating = false;
        _p.generationPhase = GenerationPhase.idle;
        await _saveChat();
        _d.notify();
        return;
      }

      final presenceContextOn = _storageService.memorySettings.groupPresenceContextEnabled;
      if (_cast.memory.needsView &&
          _activeGroup != null &&
          guestSpeaker == null &&
          !t.facilitatesScenario &&
          mode != GenerationMode.impersonate) {
        final speakerId = _getCharacterIdFromCard(speakingCharacter);
        if (mode == GenerationMode.normal && directUserSend && !replayingReply) {
          final returningByAddress =
              _awayPulse.consumingReturnSpeak &&
              _awayPulse.pendingReturnForcedByAt &&
              _awayPulse.pendingReturnSpeakId == speakerId;
          if (_cast.memory.acceptInvitationFor(
            speakingCharacter,
            returningByAddress: returningByAddress,
            enabled: presenceContextOn,
          )) {
            await _saveChat();
          }
        }
        final sessionId = _session.currentSessionId;
        if (_sessions.history.hasMore) {
          await _sessions.window.awaitHistoryHydrated();
          if (_session.currentSessionId != sessionId || _p.cancelRequested) {
            _p.isGenerating = false;
            _p.generationPhase = GenerationPhase.idle;
            _p.cancelRequested = false;
            _p.generationStartTime = null;
            return;
          }
        }
        final capacity = _koboldService.povCacheCapacity;
        final cast = _session.groupCharacters.map(_getCharacterIdFromCard).toList()..sort();
        // Reserve one common slot for overflow speakers. Rotating three
        // speakers through two LRU slots would otherwise miss on every turn.
        final shared = capacity != null && capacity < cast.length &&
            !cast.take(capacity - 1).contains(speakerId) &&
            (_llmProvider == null || _llmProvider!.isLocal);
        t.speakerHistory = SpeakerHistory(
          member: _groupStore.memberForWrite(speakerId),
          sessionId: _session.currentSessionId ?? '',
          speakerId: speakerId,
          messages: _session.messages,
          visible: _cast.memory.speakerVisibility(speakingCharacter),
          common: shared ? _cast.memory.commonAudience() : const [],
          splitShared: shared,
        );
      }
      // Realism helper prompts follow the reply's speaker view for this turn.
      speakerView = t.speakerHistory?.visibleMessages;
      _g.turnTranscript = speakerView;
      _g.promiseDebt.promptView = t.speakerHistory;
      if (t.speakerHistory != null) {
        final member = _groupStore.memberForWrite(t.speakerHistory!.speakerId);
        t.awayExperienceBlock = member.awayCare.prompt;
      }

      _groupStore.turnSpeakerId = (_activeGroup != null && guestSpeaker == null)
          ? _getCharacterIdFromCard(speakingCharacter)
          : null;

      if (guestSpeaker == null &&
          _activeGroup != null &&
          !entry.isLiteTurn(t) &&
          _realismActiveThisMode) {
        if (mode == GenerationMode.continue_ || skipSpeakerEval) {
          final sid = _getCharacterIdFromCard(speakingCharacter);
          if (sid.isNotEmpty) _realismDance.loadIntoScalars(sid);
        } else {
          await _realismDance.evaluateForUpcomingSpeaker(speakingCharacter);
          if (_realismEvalCancelled) {
            _clockReader.applyTipClock();
            _pendingRealismMetadata = null;
            _needsSimulation.consumePendingCatastrophe();
            _realismEvalCancelled = false;
            _p.isGenerating = false;
            _p.generationPhase = GenerationPhase.idle;
            _p.generationStartTime = null;
            await _saveChat();
            _d.notify();
            return;
          }
        }
      } else if (guestSpeaker == null && _directing && !entry.isLiteTurn(t)) {
        final directedDesire =
            mode != GenerationMode.continue_ && !skipSpeakerEval;
        _realismDance.prepareDirectedSpeaker(
          speakingCharacter,
          stamp: directedDesire,
        );
        if (directedDesire) {
          await _g.afterglowDesire.evaluateForDirectedSpeaker(
            speakingCharacter,
          );
        }
      }

      if (guestSpeaker == null && mode != GenerationMode.continue_) {
        await _controls.bogeys.settleOwed(
          _getCharacterIdFromCard(speakingCharacter),
        );
      }

      await _prompts.assembleBlocks(t);
      await _prompts.buildPlan(t);
      await _prompts.retrieveMemories(t);
      await _prompts.dispatch(t);
      if (await stream.consume(t)) {
        return; // user cancel: turn halted (H2)
      }
      _p.holdPostGenerating();
      settlingLeased = true;
      await postGen.finalize(t);
    } catch (e) {
      _clockWriter.restoreCapturedThroughReader();
      if (!t.continuesScenario && t.thinkStartedAt != null) t.sealThinkClock();
      final wasCancelled = _p.cancelRequested;
      _p.drainTimer?.cancel();
      _p.drainTimer = null;
      _p.tokenBuffer.clear();
      _p.isGenerating = false;
      _p.cancelRequested = false;
      _p.generationProgress = 0.0;
      _p.generationPhase = GenerationPhase.idle;
      _p.prefillStartTime = null;
      _p.prefillPromptTokens = 0;
      _p.generationStartTime = null;

      final treatAsCancel = wasCancelled || looksLikeBackendUnreachable(e);

      if (treatAsCancel) {
        await stops.haltStoppedTurn(
          t,
          !t.continuesScenario && t.thinkStartedAt != null
              ? t.streamTarget
              : null,
        );
        return;
      }

      t.discardEmptyScenarioDraft(_session.messages);
      final errorMsg = friendlyGenerationError(e.toString());

      _session.messages.add(statusBannerMessage(errorMsg));

      _p.tokenBroadcast.add('__ERROR__');
      _p.sentenceBuffer = '';
      _p.sentenceBroadcast.add('__DONE__');

      if (t.originalModelName != null && _llmProvider != null) {
        _llmProvider!.openRouterService.configure(
          modelName: t.originalModelName,
        );
      }

      _d.notify();
    } finally {
      // Never clear the transcript installed by a superseding turn.
      if (identical(_g.turnTranscript, speakerView)) _g.turnTranscript = null;
      if (epoch == _p.generationEpoch &&
          innerSession == _session.currentSessionId &&
          !privateTurn &&
          mode == GenerationMode.normal &&
          guestSpeaker == null) {
        final landed = t.replyLanded ? t.streamTarget : null;
        if (landed == null || landed.displayText.trim().isEmpty) {
          final meta = landed?.activeMetadata ?? _g.registers.pending;
          if (meta?['innerLifeBefore'] != null) {
            _g.mood.rollbackInner(meta);
            await _saveChat();
          }
        }
      }
      _llmProvider?.endMouthSpeech();
      if (identical(_g.promiseDebt.promptView, t.speakerHistory)) {
        _g.promiseDebt.promptView = null;
      }
      _groupStore.turnSpeakerId = null;
      _session.turnSpeaker = null;
      final rotation = t.rotationBeforePick;
      if (rotation != null && !t.replyLanded) {
        _session.groupManager?.restoreRotation(rotation);
      }
      _awayPulse.finishTurn();
      if (settlingLeased) _p.releasePostGenerating();
      if (!_p.isPostGenerating) {
        _p.postGenAbortRequested = false;
        _isCancellingRealismEval = false;
        _realismEvalCancelled = false;
        _d.notify();
      }
    }
  }

  void enterPrefill(GenTurn t, String prompt) {
    _p.generationPhase = GenerationPhase.prefilling;
    _p.prefillStartTime = DateTime.now();
    _p.prefillPromptTokens = (prompt.length / 4).ceil(); // Rough placeholder
    _d.notify();

    final isLocalBackend = t.isLocalBackend =
        _llmProvider == null || _llmProvider!.isLocal;
    if (isLocalBackend) {
      _koboldService.countTokens(prompt).then((realCount) {
        if (_p.generationPhase == GenerationPhase.prefilling && realCount > 0) {
          _p.prefillPromptTokens = realCount;
          debugPrint(
            '[Prefill] Actual token count from tokenizer: $realCount (was ~${(prompt.length / 4).ceil()} est)',
          );
          _d.notify();
        }
      });

      t.perfPoller = Timer.periodic(const Duration(seconds: 2), (_) async {
        if (_p.generationPhase != GenerationPhase.prefilling) {
          t.perfPoller?.cancel();
          t.perfPoller = null;
          return;
        }
        final perf = await _koboldService.fetchPerf();
        if (perf != null) {
          _p.lastPerfData = perf;
          _d.notify();
        }
      });
    }
  }
}
