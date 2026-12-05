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

import 'scenario_prompt.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/reply_receipts.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class TurnStream {
  TurnStream(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  PromptAssembler get _prompts => _d.doors.prompts();
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  KoboldService get _koboldService => _d.services.kobold;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  String? _getCharacterIdForCard(CharacterCard card) =>
      _session.characterIdFor(card);

  MoodRegisters get _mood => _g.mood;
  Map<String, dynamic>? get _pendingRealismMetadata => _g.registers.pending;
  set _pendingRealismMetadata(Map<String, dynamic>? v) =>
      _g.registers.pending = v;
  void _stampReplyContext(ChatMessage target, {required bool continuing}) =>
      _prompts.budget.stampReplyContext(target, continuing: continuing);
  StandingMood get _standingMood => _g.standingMood;

  Future<bool> consume(GenTurn t) async {
    if (await _consumeDraft(t)) return true;
    final retry = t.startScenarioRetry;
    if (retry == null) return false;
    if (t.epoch != _p.generationEpoch) return true;
    final screened = t.screenScenarioDraft();
    if (screened.rejection == null || screened.text.trim().isNotEmpty) {
      return false;
    }

    bool stillWant() =>
        !_p.cancelRequested && t.epoch == _p.generationEpoch && t.matchesScenarioDraftTarget(_session.messages.lastOrNull);

    final started = stillWant() && await retry(stillWant);
    if (t.epoch != _p.generationEpoch) return true;
    if (_p.cancelRequested) {
      await _e.stops.haltStoppedTurn(t, null);
      return true;
    }
    return started && await _consumeDraft(t, retryingScenario: true);
  }

  Future<bool> _consumeDraft(GenTurn t, {bool retryingScenario = false}) async {
    t.accumulatedResponse = "";
    bool stopFound = false;
    _p.tokenBuffer.clear();
    _p.displayedTokenCount = 0;
    _p.tokenTimestamps.clear();
    bool streamDone = false;
    bool _thinkStarted = false;
    bool _thinkEnded = false;

    String originalText = '';
    String targetSender;
    bool isUserTarget;

    if (!retryingScenario && _pendingRealismMetadata != null) {
      _standingMood.stamp(_pendingRealismMetadata!);
      _mood.stampCause(_pendingRealismMetadata!);
    }

    if (t.mode == GenerationMode.continue_ || retryingScenario) {
      if (!retryingScenario) {
        final captured = t.scenarioContinueTarget;
        t.streamTarget = captured?.reply ?? _session.messages.last;
        t.continuePrefix = closeOpenThink(
          captured?.text ?? t.streamTarget.text,
        );
      }
      originalText = t.continuePrefix;
      targetSender = t.streamTarget.sender;
      isUserTarget = t.streamTarget.isUser;
    } else {
      originalText = t.continuePrefix; // a rewrite's seed; else empty
      targetSender = t.mode == GenerationMode.normal
          ? t.speakingCharacter.name : _userPersonaService.persona.name;
      isUserTarget = t.mode == GenerationMode.impersonate;
      Map<String, dynamic>? initialMetadata;
      if (_e.entry.isLiteTurn(t)) {
        var skip = _pendingRealismMetadata?['time_skip_to'] as String? ?? '';
        if (skip.isEmpty) {
          for (var i = _session.messages.length - 1; i >= 0; i--) {
            final m = _session.messages[i];
            if (m.isUser || m.sender == 'System') continue;
            skip = m.activeMetadata?['time_skip_to'] as String? ?? '';
            break;
          }
        }
        initialMetadata = liteSkipMetadata(skip, _pendingRealismMetadata);
      } else if (_pendingRealismMetadata == null) {
        initialMetadata = null;
      } else {
        initialMetadata = Map<String, dynamic>.from(_pendingRealismMetadata!)
          ..remove('needs_time_wear');
      }
      if (t.facilitatesScenario && !isUserTarget) {
        initialMetadata = {
          ...?initialMetadata, 'presentation': scenarioPresentation,
        };
      }
      debugPrint(
        '[Realism:Metadata] PRE-GEN attach (needs_deltas + any post-gen ' 'deltas are added AFTER this): ' 'bond_delta=${initialMetadata?['bond_delta']}, ' 'keys=${initialMetadata?.keys.toList()}',
      );
      t.streamTarget = ChatMessage(
        text: "", sender: targetSender, isUser: isUserTarget, characterId: t.mode == GenerationMode.normal
            ? _getCharacterIdForCard(t.speakingCharacter) : null,
        metadata: initialMetadata, swipeMetadata: initialMetadata != null ? [initialMetadata] : null,
      );
      _session.messages.add(t.streamTarget);
      t.replyLanded = true;
      _pendingRealismMetadata = null;
    }
    stampTurnReceipts(t);
    _stampReplyContext(
      t.streamTarget, continuing: t.mode == GenerationMode.continue_,
    );
    if (t.mode != GenerationMode.continue_) {
      _d.doors.cast().memory.stamp(
        t.streamTarget, speaker: t.mode == GenerationMode.normal ? t.speakingCharacter : null,
      );
    }
    final streamTarget = t.streamTarget;
    _p.streamingScenarioProse = t.facilitatesScenario && !isUserTarget;

    final displayedBuf = StringBuffer();
    var displayedInBuf = 0;
    void _flushBufferToDisplay() {
      if (t.epoch != _p.generationEpoch) return; // stale generation
      if (_p.tokenBuffer.isEmpty && _p.displayedTokenCount == 0) return;
      while (displayedInBuf < _p.displayedTokenCount &&
          displayedInBuf < _p.tokenBuffer.length) {
        displayedBuf.write(_p.tokenBuffer[displayedInBuf++]);
      }
      final displayTokens = displayedBuf.toString();
      String displayText;
      if (t.mode == GenerationMode.continue_) {
        displayText = glueContinueText(originalText, displayTokens);
      } else {
        displayText = (originalText + displayTokens).trimLeft();
      }
      streamTarget.text = displayText;
      _p.notifyStreamListeners();
    }

    final isRemoteBackend = _llmProvider != null && !_llmProvider!.isLocal;
    final bufferEnabled = isRemoteBackend
        ? false : _storageService.uiSettings.displayBufferEnabled;
    final targetTps = _storageService.uiSettings.targetDisplayTps;

    void _startDrainTimer() {
      if (_p.drainTimer != null) return;
      final interval = Duration(milliseconds: (1000.0 / targetTps).round());
      _p.drainTimer = Timer.periodic(interval, (_) {
        if (t.epoch != _p.generationEpoch) {
          _p.drainTimer?.cancel();
          _p.drainTimer = null;
          return;
        } // stale
        if (_p.displayedTokenCount < _p.tokenBuffer.length) {
          _p.displayedTokenCount++;
          _flushBufferToDisplay();
        } else if (streamDone) {
          _p.drainTimer?.cancel();
          _p.drainTimer = null;
        }
      });
    }

    final maxStopLen = t.stopList.fold<int>(
      0, (m, s) => s.length > m ? s.length : m,
    );
    var tpsWindowStart = 0;

    final sceneReply = t.facilitatesScenario
        ? ScenarioReplyStream(t.stopList) : null;
    if (sceneReply != null &&
        t.g2.resolveOutputSanitizerEnabled(_storageService)) {
      t.scenarioSanitizerRules = t.g2.resolveOutputSanitizerRules(
        _storageService,
      );
    }
    void publishScene({bool done = false}) {
      if (sceneReply == null || t.buffersScenarioReply) return;
      final accepted = sceneReply.take(t.accumulatedResponse, done: done);
      if (accepted.isNotEmpty) _p.tokenBuffer.add(accepted);
      _p.publishReplyText(
        accepted, speech: sceneReply.speechText(accepted, done: done),
      );
    }

    await for (final token in t.stream) {
      if (retryingScenario && t.epoch != _p.generationEpoch) return true;
      if (_p.cancelRequested) break;
      t.accumulatedResponse += token;
      _p.tokensGenerated++;
      _p.tokenTimestamps.add(DateTime.now());
      final tailStart =
          (t.accumulatedResponse.length -
                  token.length - (maxStopLen > 8 ? maxStopLen : 8) + 1)
              .clamp(0, t.accumulatedResponse.length);

      if (_p.tokensGenerated == 1) {
        t.perfPoller?.cancel();
        t.perfPoller = null;
        if (t.isLocalBackend) {
          _koboldService.fetchPerf().then((perf) {
            if (perf != null) {
              _p.lastPerfData = perf;
            }
          });
        }
        _p.prefillStartTime = null;
      }

      if (sceneReply == null) _p.publishReplyText(token);
      _p.generationProgress = _p.maxTokens > 0
          ? (_p.tokensGenerated / _p.maxTokens).clamp(0.0, 1.0) : 0.0;

      final tailLower = t.accumulatedResponse
          .substring(tailStart) .toLowerCase();
      if (!_thinkStarted && tailLower.contains('<think>')) {
        _thinkStarted = true;
        final startedAt = t.thinkStartedAt = DateTime.now();
        _p.generationPhase = GenerationPhase.thinking;
        if (!t.continuesScenario) {
          streamTarget.thinkingStartTime = startedAt.millisecondsSinceEpoch;
        }
      }
      final closeIdxInTail = (_thinkStarted && !_thinkEnded)
          ? tailLower.indexOf('</think>') : -1;
      final thinkClosedThisChunk = closeIdxInTail != -1;

      if (!_thinkStarted || _thinkEnded || thinkClosedThisChunk) {
        final scanFrom = thinkClosedThisChunk
            ? tailStart + closeIdxInTail + '</think>'.length : tailStart;
        for (final stop in t.stopList) {
          final index = t.accumulatedResponse.indexOf(stop, scanFrom);
          if (index != -1) {
            final trimmedTotal = t.accumulatedResponse.substring(0, index);
            final previousTotal = _p.tokenBuffer.join();
            final lastTokenContribution = trimmedTotal.substring(
              previousTotal.length.clamp(0, trimmedTotal.length),
            );
            if (sceneReply == null && lastTokenContribution.isNotEmpty) {
              _p.tokenBuffer.add(lastTokenContribution);
            }
            t.accumulatedResponse = trimmedTotal;
            stopFound = true;
            break;
          }
        }
      }

      if (sceneReply != null) {
        publishScene(done: stopFound);
      } else if (!stopFound) {
        _p.tokenBuffer.add(token);
      }

      if (thinkClosedThisChunk) {
        _thinkEnded = true;
        _p.generationPhase = bufferEnabled
            ? GenerationPhase.buffering : GenerationPhase.generating;
        final startedAt = t.thinkStartedAt;
        if (!t.continuesScenario && startedAt != null) {
          streamTarget.thinkingDurationMs = DateTime.now()
              .difference(startedAt) .inMilliseconds;
        }
      }
      if (!_thinkStarted && _p.tokensGenerated == 1) {
        _p.generationPhase = bufferEnabled
            ? GenerationPhase.buffering : GenerationPhase.generating;
      }

      if (bufferEnabled) {
        final now = DateTime.now();
        final cutoff = now.subtract(const Duration(seconds: 3));
        while (tpsWindowStart < _p.tokenTimestamps.length &&
            !_p.tokenTimestamps[tpsWindowStart].isAfter(cutoff)) {
          tpsWindowStart++;
        }
        final recentCount = _p.tokenTimestamps.length - tpsWindowStart;
        final windowStart = tpsWindowStart < _p.tokenTimestamps.length
            ? _p.tokenTimestamps[tpsWindowStart] : _p.generationStartTime!;
        final windowElapsed =
            now.difference(windowStart).inMilliseconds / 1000.0;
        final currentTps = (recentCount >= 2 && windowElapsed > 0)
            ? recentCount / windowElapsed : (_p.tokensGenerated > 0
                  ? _p.tokensGenerated /
                        (now
                                .difference(_p.generationStartTime!) .inMilliseconds /
                            1000.0)
                  : 0.0);

        if (_p.drainTimer == null && _p.tokensGenerated >= 10) {
          final bufferDuration =
              _storageService.uiSettings.bufferDurationSeconds;
          int bufferTarget;
          if (currentTps > 0) {
            bufferTarget = (currentTps * bufferDuration).round().clamp(
              5, _p.maxTokens,
            );
          } else {
            bufferTarget = 30; // Fallback if TPS unknown
          }

          if (_p.tokenBuffer.length >= bufferTarget) {
            _p.generationPhase = GenerationPhase.generating;
            _startDrainTimer();
          }
        } else if (_p.drainTimer != null) {
          final remaining = _p.tokenBuffer.length - _p.displayedTokenCount;
          if (remaining <= 3 && !streamDone) {
            _p.drainTimer?.cancel();
            _p.drainTimer = null;
            _p.generationPhase = GenerationPhase.buffering;
          }
        }
      } else {
        _p.generationPhase = GenerationPhase.generating;
        _p.displayedTokenCount = _p.tokenBuffer.length;
        _flushBufferToDisplay();
      }

      _p.notifyStreamListeners();

      if (stopFound) break;
    }

    streamDone = true;
    _p.cancelStreamNotifyThrottle();
    if (!_p.cancelRequested) publishScene(done: true);

    if (_p.cancelRequested) {
    } else if (!bufferEnabled) {
      _p.displayedTokenCount = _p.tokenBuffer.length;
      _flushBufferToDisplay();
    } else if (_p.drainTimer == null) {
      _startDrainTimer();
      while (_p.displayedTokenCount < _p.tokenBuffer.length &&
          !_p.cancelRequested) {
        await Future.delayed(const Duration(milliseconds: 16));
      }
      _p.drainTimer?.cancel();
      _p.drainTimer = null;
    } else {
      while (_p.displayedTokenCount < _p.tokenBuffer.length &&
          !_p.cancelRequested) {
        await Future.delayed(const Duration(milliseconds: 16));
      }
      _p.drainTimer?.cancel();
      _p.drainTimer = null;
    }

    if (_p.cancelRequested) {
      await _e.stops.haltStoppedTurn(
        t, t.continuesScenario ? null : streamTarget,
      );
      return true;
    }
    if (!t.continuesScenario) t.sealThinkClock();
    return false;
  }
}
