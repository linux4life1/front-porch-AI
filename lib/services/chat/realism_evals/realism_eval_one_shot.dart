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

import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/fused_eval_fire.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine.dart' show recentExchangeThroughLastUser;
import 'package:front_porch_ai/services/chat/realism_evals/realism_batch_collector.dart';
import 'package:front_porch_ai/services/chat/realism_evals/realism_eval_support.dart';
import 'package:front_porch_ai/services/chat/realism_evals.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/utils/utils.dart';

class RealismEvalOneShot {
  final RealismEvals evals;
  final RealismEvalSupport support;
  final RealismBatchCollector batch;

  RealismEvalOneShot({required this.evals, required this.support, required this.batch});

  Future<void> evaluateOneShotCall({void Function(String)? onChunk}) async {
    if (!evals.getRealismEnabled()) return;
    if (evals.getActiveCharacter() == null && evals.getActiveGroup() == null) {
      return;
    }
    if (evals.getActiveGroup() != null && evals.getIsObserverMode()) return;

    final accept = evals.beginMood?.call();
    final recent = recentExchangeThroughLastUser(evals.getMessages(), take: 6, group: evals.getActiveGroup() != null);

    if (evals.getActiveCharacter() == null) {
      return;
    }
    final char = evals.getActiveCharacter()!;
    final charName = char.name;
    final userName = evals.getUserName();

    final dossier = evals.getCharacterDossier(char);
    final standing = RealismPromptBuilder.standingContext(
      charName: charName,
      userName: userName,
      shortTermTier: evals.relationshipService.shortTermTierName,
      longTermTier: evals.relationshipService.longTermTierName,
      trustTier: evals.relationshipService.trustTierName,
      trustLevel: evals.relationshipService.activeTrustLevel,
      trustLimit: evals.relationshipService.trustLimit,
      emotion: evals.getCharacterEmotion(),
      emotionIntensity: evals.getEmotionIntensity(),
      posture: evals.relationshipService.spatialStance,
      emotionCause: evals.getEmotionCause?.call() ?? '',
      emotionHeldTurns: evals.getEmotionHeldTurns?.call() ?? 0,
    );
    final arousalEnabled = evals.nsfwService.nsfwCooldownEnabled;
    final labels = evals.getExpressionEnabled() ? EmotionLabels.all : const <String>[];
    final primary = evals.getPrimaryObjective();
    final openGoals = [for (final o in evals.getActiveObjectives()) o.objective];
    final recentEnded = await evals.getRecentEndedObjectives?.call() ?? const <String>[];

    String buildPrompt({required bool toolsMode}) => RealismPromptBuilder.oneShotEvalPrompt(
      preferences: evals.getPreferences?.call() ?? '',
      charName: charName,
      userName: userName,
      dossier: dossier,
      standing: standing,
      recent: recent,
      arousalEnabled: arousalEnabled,
      arousalLevel: evals.nsfwService.arousalLevel,
      heatEnabled: evals.nsfwService.heatOn,
      refractoryMinutesLeft: evals.nsfwService.refractoryMinutesRemaining,
      clockRunning: evals.nsfwService.clockRunning,
      refractorySoft: evals.nsfwService.refractory.soft,
      warmthTailMinutes: evals.nsfwService.refractoryTailMinutes,
      mutualOpening: evals.getMutualOpening(),
      pcdActive: evals.getPcdActive(),
      allowedEmotionLabels: labels,
      primaryObjective: primary?.objective,
      ambitions: evals.getAmbitions?.call() ?? const [],
      openGoals: openGoals,
      recentEnded: recentEnded,
      toolsMode: toolsMode,
    );
    final prompt = buildPrompt(toolsMode: false);

    final sw = Stopwatch()..start();
    var parsed = false;
    try {
      debugPrint('[Realism:OneShot] Evaluating (fused call)...');
      final raw = await fireFusedRealismEval(
        probe: evals.probe,
        backendIdentity: evals.getBackendIdentity(),
        debugLabel: kOneShotTool,
        tools: kOneShotEvalTools,
        buildPrompt: buildPrompt,
        callToText: (resp) => realismToolCallToJson(kOneShotTool, resp.calls),
        fireToolEval: evals.fireToolEval,
        fireTightText:
            evals.fireTightEval ?? (prompt, {onChunk, wallClockTimeout}) async => fusedTextFromRaw(await evals.fireLLMEval(prompt, onChunk: onChunk)),
        isCancelled: evals.isEvalCancelled,
        onChunk: onChunk,
        toolChoice: kOneShotTool,
        getPreferTextEvals: evals.getPreferTextEvals,
      );
      if (raw == null) {
        debugPrint('[Realism:OneShot] Failed — no JSON (${sw.elapsedMilliseconds} ms)');
        support.markFeelingsUnscored();
        return;
      }

      final searchText = evals.stripThinkBlocks(raw);
      final text = searchText.isNotEmpty ? searchText : raw;

      if (batch.active) {
        batch.pending.add({
          'kind': 'oneShot',
          'acceptMood': ?accept,
          'raw': text,
          'prompt': prompt,
          'scene': recent,
          'injections': {
            'personality': dossier,
            'standing': standing,
            if (labels.isNotEmpty) 'emotion_constraint': RealismPromptBuilder.emotionLabelConstraint(labels),
          },
        });
        return;
      }

      final effectiveText = await support.verifyAndApply(
        evalKind: 'oneShot',
        textAfterStrip: text,
        promptUsed: prompt,
        sceneForContext: recent,
        injections: {
          'personality': dossier,
          'standing': standing,
          if (labels.isNotEmpty) 'emotion_constraint': RealismPromptBuilder.emotionLabelConstraint(labels),
        },
      );
      final textForOneShot = effectiveText; // rebind

      support.parseAndApplyRelationshipDeltas(textForOneShot, applyArousal: true);
      parsed = true;

      await support.applyObjectiveProposal(
        evalJsonString(textForOneShot, 'proposed_objective')?.trim() ?? '',
        RegExp(r'"serves_ambition"\s*:\s*"?([^",}]*)"?').firstMatch(textForOneShot)?.group(1) ?? '',
        textForOneShot,
      );

      await support.applyEmotionalResults(textForOneShot, applyArousal: false, accept: accept);

      evals.relationshipService.updateFixationFromEvalResult(evalJsonString(textForOneShot, 'fixation_topic') ?? '', isOneShot: true);

      final reason = evalJsonString(textForOneShot, 'reason');
      debugPrint(
        '[Realism:OneShot] Done — Emotion: ${evals.getCharacterEmotion()} (${evals.getEmotionIntensity()}), '
        'Time: ${evals.timeService.timeOfDay}, Reason: ${reason ?? 'unknown'} '
        '(${sw.elapsedMilliseconds} ms)',
      );

      var pending = evals.getPendingRealismMetadata() ?? {};
      pending['emotion_label'] = evals.getCharacterEmotion();
      pending['realism_state'] = evals.captureRealismState();
      evals.setPendingRealismMetadata(pending);
    } catch (e) {
      debugPrint(
        '[Realism:OneShot] Failed: $e — falling back to dual-call on next turn '
        '(${sw.elapsedMilliseconds} ms)',
      );
      if (!parsed) support.markFeelingsUnscored();
    }
  }
}
