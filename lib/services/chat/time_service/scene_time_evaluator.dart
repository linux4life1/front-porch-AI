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

import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service/reply_jump.dart';
import 'package:front_porch_ai/services/chat/time_service/time_clock_applier.dart';
import 'package:front_porch_ai/services/chat/time_service/time_clock_state.dart';
import 'package:front_porch_ai/services/chat/today_line_tag.dart';

int? _extractMinutes(String text) {
  final m = RegExp(r'"minutes_elapsed"\s*:\s*"?(-?\d+)').firstMatch(text);
  return m == null ? null : int.tryParse(m.group(1)!);
}

String? _extractScenePlace(String text) {
  final v = judgedStringField(text, 'scene_place')?.trim();
  if (v == null || v.isEmpty || v.toLowerCase() == 'same') return null;
  return v;
}

bool _extractContinuousInstant(String text, bool? Function(String, String) extractJsonBool) =>
    extractJsonBool(text, 'continuous_instant') ?? false;

class SceneTimeEvaluator {
  SceneTimeEvaluator({
    required this.state,
    required this.applier,
    required this.isPassageOfTimeEnabled,
    required this.getClockGateSource,
    this.getPorchLifePassageOfTime,
    this.getPlannerEnabled,
    this.onTodayEval,
    this.fireToolEval,
    this.probe,
    this.getBackendIdentity,
    this.getScenePlaceOffer,
    this.onScenePlace,
    this.onNewPlace,
  });

  final TimeClockState state;
  final TimeClockApplier applier;
  final bool Function() isPassageOfTimeEnabled;
  final String Function() getClockGateSource;
  final bool Function()? getPorchLifePassageOfTime;
  final bool Function()? getPlannerEnabled;
  final FutureOr<void> Function(String line)? onTodayEval;
  final Object? fireToolEval;
  final ToolTransportProbe? probe;
  final String Function()? getBackendIdentity;

  final List<({String id, String label})>? Function()? getScenePlaceOffer;

  final void Function(String id)? onScenePlace;

  final void Function(String name, String descriptor)? onNewPlace;

  Future<String?> _fireSceneTimeEval(
    String Function({required bool toolsMode}) buildPrompt, {
    required Future<String?> Function(String prompt, {void Function(String)? onChunk}) fireLLMEval,
    void Function(String)? onChunk,
    List<Map<String, dynamic>>? tools,
  }) => fireToolEval != null && probe != null
      ? fireStructuredEval(
          probe: probe!,
          backendIdentity: getBackendIdentity?.call() ?? '',
          debugLabel: kSceneTimeTool,
          tools: tools ?? kSceneTimeEvalTools,
          buildPrompt: buildPrompt,
          callToText: (resp) => realismToolCallToJson(kSceneTimeTool, resp.calls),
          fireToolEval: fireToolEval!,
          toolChoice: kSceneTimeTool,
          fireTextEval: fireLLMEval,
          onChunk: onChunk,
        )
      : fireLLMEval(buildPrompt(toolsMode: false), onChunk: onChunk);

  Future<void> _maybeApplyTodayEval(String text) async {
    if (!(getPlannerEnabled?.call() ?? false)) return;
    final parsed = TodayLineTag.parseEvalSentence(text);
    if (parsed != null) await onTodayEval?.call(parsed);
  }

  Future<void> evaluateTimeProgressAndPostureIfNeeded({
    required String charName,
    required String recent,
    required String shortTermTierName,
    required void Function(String)? onChunk,
    required Future<String?> Function(String prompt, {void Function(String)? onChunk}) fireLLMEval,
    required String Function(String) stripThinkBlocks,
    required bool? Function(String, String) extractJsonBool,
    required void Function(String) setSpatialStance,
    required String Function() getCurrentSpatialStance,
    required String Function() getCharacterEmotion,
    required String Function() getEmotionIntensity,
    bool oneShotMode = false,
    String? oneShotText,
    bool timeOnly = false,
    bool postureOnly = false,
    bool skipClockAdvance = false,
    bool skipTodayEval = false,
    bool sceneMovesAllowed = true,
  }) async {
    final emotionCtx = !timeOnly && getCharacterEmotion().isNotEmpty
        ? '$charName is currently feeling ${getCharacterEmotion()} (${getEmotionIntensity()}). '
        : '';
    final postureCtx = !timeOnly && getCurrentSpatialStance().isNotEmpty
        ? 'Recent position reference: $charName was "${getCurrentSpatialStance()}". '
        : '';

    if (postureOnly) {
      String buildPosturePrompt({required bool toolsMode}) =>
          '${SceneTimeEvaluator.postureQuestion(charName: charName, emotionCtx: emotionCtx, postureCtx: postureCtx, displayClock: state.displayClock)}'
          'Recent conversation:\n$recent\n\n'
          '${toolsMode ? 'Report by calling the $kSceneTimeTool tool with "posture". Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY valid JSON. Do NOT use markdown code blocks — return raw JSON only.\n'
                    'Example: {"posture": "standing by the window"} or {"posture": "none"}'}';
      try {
        final raw = await _fireSceneTimeEval(buildPosturePrompt, fireLLMEval: fireLLMEval, onChunk: onChunk);
        if (raw != null) {
          final text = stripThinkBlocks(raw).isNotEmpty ? stripThinkBlocks(raw) : raw;
          final posture = SceneTimeEvaluator.parsePosture(text);
          if (posture != null) {
            setSpatialStance(posture);
          }
        }
      } catch (_) { /* no-op */ }
      debugPrint('[Realism:Posture] ${getCurrentSpatialStance()} (post-reply)');
      return;
    }

    if (!isPassageOfTimeEnabled()) {
      debugPrint(
        '[Clock] running=false source=${getClockGateSource()} '
        'porchLife=${getPorchLifePassageOfTime?.call()} '
        'reason=porch_life_off',
      );
      return;
    }
    if (skipClockAdvance) {
      debugPrint('[Realism:Time] follow-up speaker — clock already moved');
      return;
    }

    final newDayCorroborated = newDayCorroboration.hasMatch(recent);

    final sceneOffer = (sceneMovesAllowed && !postureOnly) ? getScenePlaceOffer?.call() : null;
    final scenePlaceOn = sceneOffer != null && sceneOffer.isNotEmpty;
    void maybeOfferSceneMove(String text) {
      if (!scenePlaceOn) return;
      final said = _extractScenePlace(text);
      if (said == null) return;
      if (said.toLowerCase() == 'new') {
        final name = judgedStringField(text, 'new_place_name')?.trim() ?? '';
        final desc = judgedStringField(text, 'new_place_descriptor')?.trim() ?? '';
        if (name.isEmpty) {
          debugPrint(
            '[Realism:Scene] scene_place "new" without a name — ignored '
            '(unnamed side streets never qualify)',
          );
          return;
        }
        onNewPlace?.call(name, desc);
        return;
      }
      if (onScenePlace == null) return;
      for (final p in sceneOffer) {
        if (p.id.toLowerCase() == said.toLowerCase()) {
          onScenePlace!(p.id);
          return;
        }
      }
      debugPrint('[Realism:Scene] scene_place "$said" is not an offered id — ignored');
    }

    void logSuppressedNewDay() => debugPrint(
      '[Realism:Time] new_day=true suppressed — no sleep/wake language '
      'in the recent exchange (hallucination guard)',
    );

    Future<void> applyVerdict(String text) async {
      final saidNewDay = extractJsonBool(text, 'new_day') ?? false;
      final jump = ReplyJump.read(text, recent);
      if (jump != null) {
        await applier.applyReplyJump(jump, slept: saidNewDay && newDayCorroborated);
        state.oocSkipMovedClockThisTurn = false;
        maybeOfferSceneMove(text);
        return;
      }
      if (saidNewDay && !newDayCorroborated) logSuppressedNewDay();
      await applier.applyElapsed(
        minutes: _extractMinutes(text),
        newDay: saidNewDay && newDayCorroborated,
        continuousInstant: _extractContinuousInstant(text, extractJsonBool),
      );
      maybeOfferSceneMove(text);
    }

    final skipOwnsClock = state.oocSkipMovedClockThisTurn;
    state.oocSkipMovedClockThisTurn = false;

    if (oneShotMode) {
      final text = oneShotText ?? '';
      if (skipOwnsClock) {
        debugPrint(
          '[Realism:Time] OOC skip owns this turn — one-shot clock '
          'movement suppressed',
        );
        if (!skipTodayEval) await _maybeApplyTodayEval(text);
        return;
      }
      await applyVerdict(text);
      if (!skipTodayEval) await _maybeApplyTodayEval(text);
      debugPrint('[Realism:Time] One-shot elapsed applied → ${state.displayClock} (Day ${state.dayCount})');
      return;
    }

    final plannerToday = getPlannerEnabled?.call() ?? false;
    final sceneRuleNumber = plannerToday ? 6 : 5;
    var sceneRule = '';
    if (scenePlaceOn) {
      final ids = sceneOffer.map((p) => '"${p.id}" (${p.label})').join(', ');
      sceneRule =
          '$sceneRuleNumber. "scene_place": where the reply LEAVES the '
          'scene. Answer "same" unless the narration actually ARRIVES at '
          'one of these places: $ids. Answer "new" (plus "new_place_name" '
          'with its exact name and a one-line "new_place_descriptor") '
          'only when they arrive at a NAMED place NOT in that list — an '
          'unnamed side street is "same". A plan to go somewhere, or a '
          'mention of it, is "same". The characters must BE there by the '
          'end of the reply.\n';
    }
    final timeRules =
        '1. "minutes_elapsed": how many in-story minutes passed during the completed reply that was JUST written (integer, 1-${StoryClock.maxMinutesPerTurn} for a finished spoken exchange). '
        'This sets the clock the NEXT speaker will be told. '
        'Most conversational exchanges take 2-15 minutes; if unsure, use 5. Activities (a meal, a walk, a task, travel) take longer. '
        'Do NOT report 0 for a finished spoken reply.\n'
        '2. "continuous_instant": true ONLY when the scene is one continuous instant (mid-action, mid-sentence, the same moment with no time passing). '
        'A completed spoken reply is never a continuous instant. When true, minutes_elapsed is ignored and the clock stays still.\n'
        '3. "new_day": true ONLY if the conversation explicitly transitioned to the next day (slept, woke up, scene break). false otherwise. '
        'Merely MENTIONING yesterday, tomorrow, or another day does NOT count — the characters must actually cross a night.\n'
        '4. "days_elapsed": ONLY when the reply just written explicitly narrates a jump of one or more whole days ("a week later", "three days passed"), the number of days skipped (1-365). Otherwise 0. Mentioning a date or a plan is not a jump. With a jump, "lands_at": the time of day it lands at if the reply says (dawn, morning, late_morning, afternoon, evening, night, or 24-hour HH:MM), else blank. '
        '"hours_elapsed": ONLY when the reply explicitly narrates a jump of hours, not days ("six hours later", "a few hours pass"), the whole hours skipped (1-23). Otherwise 0.\n'
        '${plannerToday ? '5. "today_sentence": one sentence of what they are doing or planning today. '
                  'Empty or "none" abandons the current hold. Omit to keep it.\n' : ''}'
        '$sceneRule';

    String buildPrompt({required bool toolsMode}) =>
        'You are evaluating how much story time just passed'
        '${timeOnly ? '' : ' for $charName'}.\n\n'
        '${timeOnly ? '' : '$emotionCtx$postureCtx'
                  'Relationship tension: $shortTermTierName.\n'}'
        'Current story time: ${state.displayClock} on ${state.narrativeWeekday}, Day ${state.dayCount}.\n\n'
        '$timeRules\n'
        'Recent conversation:\n$recent\n\n'
        '${toolsMode ? 'Report by calling the $kSceneTimeTool tool with "minutes_elapsed", "continuous_instant", "new_day", "days_elapsed", and "hours_elapsed"${plannerToday ? ' and "today_sentence"' : ''}${scenePlaceOn ? ', "scene_place", "new_place_name" and "new_place_descriptor"' : ''}. Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY a flat JSON object containing "minutes_elapsed", "continuous_instant", "new_day", "days_elapsed", and "hours_elapsed"${plannerToday ? ' and "today_sentence"' : ''}${scenePlaceOn ? ', "scene_place", "new_place_name" and "new_place_descriptor"' : ''}. '
                  'Do NOT use markdown code blocks — return raw JSON only.'}';

    try {
      final raw = await _fireSceneTimeEval(
        buildPrompt,
        fireLLMEval: fireLLMEval,
        onChunk: onChunk,
        tools: plannerToday ? kSceneTimeOnlyEvalToolsWithToday : kSceneTimeOnlyEvalTools,
      );
      if (raw != null) {
        final text = stripThinkBlocks(raw).isNotEmpty ? stripThinkBlocks(raw) : raw;
        if (skipOwnsClock) {
          debugPrint(
            '[Realism:Time] OOC skip owns this turn — eval clock '
            'movement suppressed',
          );
          maybeOfferSceneMove(text);
        } else {
          await applyVerdict(text);
        }
        if (!skipTodayEval) await _maybeApplyTodayEval(text);
      } else if (!skipOwnsClock) {
        await applier.applyElapsed(minutes: null, newDay: false);
      }
    } catch (e) {
      if (!skipOwnsClock) {
        await applier.applyElapsed(minutes: null, newDay: false);
      }
      debugPrint('[Realism:Time] Eval error, drifted to ${state.displayClock}: $e');
    }

    debugPrint('[Realism:Time] Time: ${state.displayClock} ${state.displayShortDate} (Day ${state.dayCount})');
  }

  static String postureQuestion({
    required String charName,
    String emotionCtx = '',
    String postureCtx = '',
    required String displayClock,
  }) =>
      '$emotionCtx$postureCtx'
      'Current time: $displayClock.\n\n'
      'What is $charName\'s current physical position and stance? Use "none" if unclear.\n'
      '- Match the posture to the current scene context and emotional state.\n'
      '- Within the same scene, maintain natural continuity (don\'t jump locations).\n'
      '- Across scene breaks or time jumps, update to the new context.\n\n';

  static String? parsePosture(String text) {
    final m = RegExp(r'"posture"\s*:\s*"([^"]+)"').firstMatch(text);
    return m?.group(1)?.trim();
  }
}
