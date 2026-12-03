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
import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/eval_lane_params.dart';
import 'package:front_porch_ai/services/chat/eval_stream_guards.dart';
import 'package:front_porch_ai/services/chat/eval_traffic.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/services.dart';

import 'package:front_porch_ai/services/chat/llm_eval_engine/llm_eval_engine.dart';

export 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';

const Duration kEvalStreamChunkTimeout = Duration(seconds: 180);

const Duration kEvalEmptyStreamSettle = Duration(seconds: 2);

const Duration kEvalConnectionDropSettle = Duration(seconds: 3);

const Duration kEvalToolCallTimeout = Duration(minutes: 6);

const double kScalarEvalRepeatPenalty = 1.0;

class LlmEvalEngine {
  final CharacterCard? Function() getActiveCharacter;
  final GroupChat? Function() getActiveGroup; // note: GroupChat type from models
  final bool Function() getIsObserverMode;

  final String Function() getUserName;

  final bool Function() getRealismEnabled;

  final List<ChatMessage> Function() getMessages;

  final Object? fireToolEval;
  final ToolTransportProbe? probe;
  final String Function()? getBackendIdentity;
  final bool Function()? getPreferTextEvals;

  final LLMService Function() getLlmService;
  final bool Function() getIsLocal;
  final KoboldService? Function() getKoboldService;
  final Future<void> Function() reconnectIfAlive;
  final Future<void> Function() ensureServerIdle;
  final bool Function() getIsCancellingRealismEval;
  final bool Function() getRealismEvalCancelled;

  final Map<String, dynamic>? Function() getPendingRealismMetadata;
  final void Function(Map<String, dynamic>?) setPendingRealismMetadata;
  final Map<String, dynamic> Function({Map<String, int>? preTurn}) captureRealismState;

  final String Function() getCharacterEmotion;
  final void Function(String) setCharacterEmotion;
  final String Function() getEmotionIntensity;
  final void Function(String) setEmotionIntensity;

  final RelationshipService relationshipService;

  final Duration streamChunkTimeout;

  final Duration emptyStreamSettle;

  final Duration connectionDropSettle;

  final Duration? wallClockTimeout;

  final int thinkDumpCharCap;

  LlmEvalEngine({
    required this.getActiveCharacter,
    required this.getActiveGroup,
    required this.getIsObserverMode,
    required this.getUserName,
    required this.getRealismEnabled,
    required this.getMessages,
    this.fireToolEval,
    this.probe,
    this.getBackendIdentity,
    this.getPreferTextEvals,
    this.streamChunkTimeout = kEvalStreamChunkTimeout,
    this.emptyStreamSettle = kEvalEmptyStreamSettle,
    this.connectionDropSettle = kEvalConnectionDropSettle,
    this.wallClockTimeout,
    this.thinkDumpCharCap = kEvalThinkDumpCharCap,
    required this.getLlmService,
    required this.getIsLocal,
    required this.getKoboldService,
    required this.reconnectIfAlive,
    required this.ensureServerIdle,
    required this.getIsCancellingRealismEval,
    required this.getRealismEvalCancelled,
    required this.getPendingRealismMetadata,
    required this.setPendingRealismMetadata,
    required this.captureRealismState,
    required this.getCharacterEmotion,
    required this.setCharacterEmotion,
    required this.getEmotionIntensity,
    required this.setEmotionIntensity,
    required this.relationshipService,
  });

  String stripThinkBlocks(String text) => stripEvalThinkBlocks(text);

  int? extractJsonInt(String text, String key) => evalJsonInt(text, key);

  bool? extractJsonBool(String text, String key) => evalJsonBool(text, key);

  Future<String?> evaluateNeedsImpactCall(
    String responseText, {
    void Function(String)? onChunk,
    String? userCritique,
    Map<String, int>? previousDeltas,
    Map<String, int>? currentNeeds,
    bool awayScene = false,
    Set<String> onlyNeeds = const {},
  }) => NeedsImpactCall(this).run(
    responseText,
    onChunk: onChunk,
    userCritique: userCritique,
    previousDeltas: previousDeltas,
    currentNeeds: currentNeeds,
    awayScene: awayScene,
    onlyNeeds: onlyNeeds,
  );

  Future<String?> fireLLMEval(
    String prompt, {
    void Function(String)? onChunk,
    double repeatPenalty = kEvalLaneRepeatPenalty,
    String label = 'eval',
    bool salvageReasoning = true,
    int? maxLength,
    Duration? wallClockTimeout,
    int? thinkDumpCharCap,
    bool Function(String accumulated)? stopWhen,
    bool abortClientOnStop = false,
    void Function()? onGuardAbort,
  }) async {
    final llm = getLlmService();
    final bool effectiveIsLocal = getIsLocal();
    if (effectiveIsLocal) {
      final kobold = getKoboldService();
      if (kobold != null && !kobold.isProcessRunning) {
        await reconnectIfAlive();
      }
      if (kobold != null && !kobold.isProcessRunning) return null;
    } else {
      if (!llm.isReady) return null;
    }

    final params = evalLaneParams(
      prompt: prompt,
      repeatPenalty: repeatPenalty,
      salvageReasoning: salvageReasoning,
      maxLength: maxLength ?? kEvalLaneMaxLength,
    );
    final wallLimit = wallClockTimeout ?? this.wallClockTimeout;
    final dumpCap = thinkDumpCharCap ?? this.thinkDumpCharCap;
    bool jsonReady(String acc) {
      if (stopWhen != null) return stopWhen(acc);
      return parseEvalJsonObject(stripThinkBlocks(acc)) != null;
    }

    if (effectiveIsLocal) {
      final k = getKoboldService();
      if (k != null) await k.waitForIdle();
    }

    final trafficWatch = Stopwatch()..start();
    String response = '';
    var guardAbort = false;
    for (int attempt = 0; attempt < 2; attempt++) {
      if (getIsCancellingRealismEval() || getRealismEvalCancelled()) {
        debugPrint('[Realism] evaluation cancelled before attempt ${attempt + 1}');
        return null;
      }
      try {
        bool cancelledDuringStream = false;
        var earlyJson = false;
        final slice = () {
          if (wallLimit == null) return streamChunkTimeout;
          final left = remainingBudget(trafficWatch, wallLimit);
          return left < streamChunkTimeout ? left : streamChunkTimeout;
        }();
        if (slice == Duration.zero) {
          debugPrint('[Realism] wall-clock abort ${trafficWatch.elapsedMilliseconds} ms');
          guardAbort = true;
          break;
        }
        await for (final chunk
            in llm
                .generateStream(params)
                .timeout(
                  slice,
                  onTimeout: (sink) {
                    final wall = wallLimit != null && trafficWatch.elapsed >= wallLimit;
                    sink.addError(
                      TimeoutException(
                        wall
                            ? 'eval stream: wall-clock '
                                  '${trafficWatch.elapsedMilliseconds} ms'
                            : 'eval stream: no chunk within '
                                  '${slice.inMilliseconds}ms',
                      ),
                    );
                    sink.close();
                  },
                )) {
          if (getIsCancellingRealismEval() || getRealismEvalCancelled()) {
            debugPrint('[Realism] streaming terminated via cancel');
            cancelledDuringStream = true;
            break;
          }
          if (wallLimit != null && trafficWatch.elapsed >= wallLimit) {
            debugPrint('[Realism] wall-clock abort ${trafficWatch.elapsedMilliseconds} ms');
            guardAbort = true;
            break;
          }
          response += chunk;
          if (jsonReady(response)) {
            earlyJson = true;
            onChunk?.call(chunk);
            break;
          }
          if (thinkDumpExceeded(response, cap: dumpCap, stripThink: stripThinkBlocks)) {
            debugPrint(
              '[Realism] think-dump abort chars=${response.length} '
              'ms=${trafficWatch.elapsedMilliseconds}',
            );
            guardAbort = true;
            break;
          }
          onChunk?.call(chunk);
        }
        if (cancelledDuringStream) {
          debugPrint('[Realism] streaming terminated via cancel (early exit)');
          return null;
        }
        if (guardAbort) {
          if (abortClientOnStop) {
            try {
              llm.abortGeneration();
            } catch (e) {
              debugPrint('[Realism] abortGeneration after guard: $e');
            }
          }
          break;
        }
        if (earlyJson && abortClientOnStop) {
          try {
            llm.abortGeneration();
          } catch (e) {
            debugPrint('[Realism] abortGeneration after JSON: $e');
          }
        }

        if (response.trim().isEmpty && attempt < 1) {
          if (getIsCancellingRealismEval() || getRealismEvalCancelled()) {
            debugPrint('[Realism] eval cancelled on empty stream; no retry');
            return null;
          }
          if (!effectiveIsLocal) {
            debugPrint('[Realism:Eval] Empty stream on non-local backend; no retry');
            break;
          }
          debugPrint('[Realism:Eval] Empty stream response, retrying after settle...');
          await Future.delayed(emptyStreamSettle);
          await ensureServerIdle();
          response = '';
          continue;
        }

        if (!response.endsWith('\n') && onChunk != null) {
          onChunk('\n');
          response += '\n';
        }

        if (getIsCancellingRealismEval() || getRealismEvalCancelled()) {
          debugPrint('[Realism] eval cancelled after stream; drop live apply');
          return null;
        }
        break; // stream completed cleanly — exit retry loop
      } catch (e) {
        debugPrint('[Realism:Eval] Stream error on attempt ${attempt + 1}: $e');
        if (getIsCancellingRealismEval() || getRealismEvalCancelled()) {
          debugPrint('[Realism] eval cancelled during error handling');
          return null;
        }
        final wall = wallLimit != null && (trafficWatch.elapsed >= wallLimit || e.toString().contains('wall-clock'));
        if (wall) {
          debugPrint('[Realism] wall-clock abort ${trafficWatch.elapsedMilliseconds} ms');
          guardAbort = true;
          if (abortClientOnStop) {
            try {
              llm.abortGeneration();
            } catch (err) {
              debugPrint('[Realism] abortGeneration after wall-clock: $err');
            }
          }
          break;
        }
        if (attempt >= 1) {
          return null;
        }
        debugPrint('[Realism:Eval] Retrying after connection drop (attempt ${attempt + 2})...');
        await Future.delayed(connectionDropSettle);
        if (getIsLocal()) {
          final k = getKoboldService();
          if (k != null) await ensureServerIdle();
        }
        response = '';
      }
    }

    final preview = response.length > 300 ? response.substring(0, 300) : response;
    debugPrint('[Realism:RawEval] len=${response.length} | ${preview.replaceAll('\n', '↵')}');
    EvalTraffic.current.record(
      label: label,
      lane: 'text',
      promptChars: prompt.length,
      outputChars: response.length,
      ms: trafficWatch.elapsedMilliseconds,
    );
    if (guardAbort) {
      onGuardAbort?.call();
      return null;
    }
    return response.isEmpty ? null : response;
  }
}
