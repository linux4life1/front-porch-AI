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

import 'package:front_porch_ai/services/chat/llm_eval_engine.dart' show recentExchange, recentExchangeThroughLastUser;
import 'package:front_porch_ai/services/chat/realism_evals.dart';
import 'package:front_porch_ai/services/chat/realism_evals/realism_batch_collector.dart';
import 'package:front_porch_ai/services/chat/realism_evals/realism_eval_support.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/utils/utils.dart';

class RealismEvalCalls {
  final RealismEvals evals;
  final RealismEvalSupport support;
  final RealismBatchCollector batch;

  RealismEvalCalls({required this.evals, required this.support, required this.batch});

  Future<void> evaluateRelationshipCall({void Function(String)? onChunk}) async {
    if (!evals.getRealismEnabled()) return;
    if (evals.getActiveCharacter() == null && evals.getActiveGroup() == null) {
      return;
    }
    if (evals.getActiveGroup() != null && evals.getIsObserverMode()) {
      return; // Director excluded
    }

    final recent = recentExchangeThroughLastUser(evals.getMessages(), take: 4, group: evals.getActiveGroup() != null);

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
      emotionCause: evals.getEmotionCause?.call() ?? '',
      emotionHeldTurns: evals.getEmotionHeldTurns?.call() ?? 0,
    );

    String buildPrompt({required bool toolsMode}) => RealismPromptBuilder.relationshipEvalPrompt(
      preferences: evals.getPreferences?.call() ?? '',
      ambitions: evals.getAmbitions?.call() ?? const [],
      charName: charName,
      userName: userName,
      dossier: dossier,
      standing: standing,
      recent: recent,
      toolsMode: toolsMode,
    );
    final prompt = buildPrompt(toolsMode: false);

    var parsed = false;
    try {
      debugPrint('[Realism] Evaluating relationship dynamic...');
      final raw = await support.fireEval(toolName: kRelationshipTool, tools: kJudgeEvalTools, buildPrompt: buildPrompt, onChunk: onChunk);
      if (raw == null) {
        debugPrint('[Realism:Relationship] Failed — no answer');
        support.markFeelingsUnscored();
        return;
      }

      final searchText = evals.stripThinkBlocks(raw);
      final text = searchText.isNotEmpty ? searchText : raw;

      if (batch.active) {
        batch.pending.add({
          'kind': 'relationship',
          'raw': text,
          'prompt': prompt,
          'scene': recent,
          'injections': {'personality': dossier, 'standing': standing},
        });
        return;
      }

      final effectiveText = await support.verifyAndApply(
        evalKind: 'relationship',
        textAfterStrip: text,
        promptUsed: prompt,
        sceneForContext: recent,
        injections: {'personality': dossier, 'standing': standing},
      );

      final res = support.parseAndApplyRelationshipDeltas(effectiveText, applyArousal: false);
      parsed = true;

      debugPrint(
        '[Realism:Relationship] Bond: ${res.bondDelta} (${res.bondReason.isNotEmpty ? res.bondReason : 'no reason'}) | Trust: ${res.trustDelta} (${res.trustReason.isNotEmpty ? res.trustReason : 'no reason'})',
      );
      debugPrint('[Realism:Metadata] _pendingRealismMetadata keys after relationship eval: ${evals.getPendingRealismMetadata()?.keys}');
    } catch (e) {
      debugPrint('[Realism:Relationship] Failed: $e');
      if (!parsed) support.markFeelingsUnscored();
    }
  }

  Future<void> evaluateEmotionalStateCall({void Function(String)? onChunk}) async {
    if (!evals.getRealismEnabled()) return;
    if (evals.getActiveCharacter() == null && evals.getActiveGroup() == null) {
      return;
    }
    if (evals.getActiveGroup() != null && evals.getIsObserverMode()) return;
    final recent = recentExchangeThroughLastUser(evals.getMessages(), take: 4, group: evals.getActiveGroup() != null);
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
      emotionCause: evals.getEmotionCause?.call() ?? '',
      emotionHeldTurns: evals.getEmotionHeldTurns?.call() ?? 0,
    );
    final arousalEnabled = evals.nsfwService.nsfwCooldownEnabled;
    final labels = evals.getExpressionEnabled() ? EmotionLabels.all : const <String>[];

    String buildPrompt({required bool toolsMode}) => RealismPromptBuilder.emotionalEvalPrompt(
      preferences: evals.getPreferences?.call() ?? '',
      ambitions: evals.getAmbitions?.call() ?? const [],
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
      toolsMode: toolsMode,
    );
    final prompt = buildPrompt(toolsMode: false);

    try {
      debugPrint(
        '[Realism] Evaluating emotional state... '
        '(nsfwArousal=${evals.nsfwService.nsfwCooldownEnabled}, '
        'arousalLevel=${evals.nsfwService.arousalLevel})',
      );
      final accept = evals.beginMood?.call();
      final raw = await support.fireEval(toolName: kEmotionalTool, tools: kJudgeEvalTools, buildPrompt: buildPrompt, onChunk: onChunk);
      if (raw == null) return;

      final searchText = evals.stripThinkBlocks(raw);
      var text = searchText.isNotEmpty ? searchText : raw;

      if (batch.active) {
        batch.pending.add({
          'kind': 'emotional_state',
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
        evalKind: 'emotional_state',
        textAfterStrip: text,
        promptUsed: prompt,
        sceneForContext: recent,
        injections: {
          'personality': dossier,
          'standing': standing,
          if (labels.isNotEmpty) 'emotion_constraint': RealismPromptBuilder.emotionLabelConstraint(labels),
        },
      );
      text = effectiveText; // rebind (var allows)

      await support.applyEmotionalResults(text, applyArousal: true, accept: accept);
      debugPrint('[Realism:Emotion] Emotion: ${evals.getCharacterEmotion()} (${evals.getEmotionIntensity()})');
    } catch (e) {
      debugPrint('[Realism:Emotion] Failed: $e');
    }
  }

  Future<void> evaluatePhysicalStateCall({
    void Function(String)? onChunk,
    bool timeOnly = false,
    bool postureOnly = false,
    bool skipClockAdvance = false,
    bool skipTodayEval = false,
    bool sceneMovesAllowed = true,
  }) async {
    if (!timeOnly) {
      if (!evals.getRealismEnabled()) return;
      if (evals.getActiveCharacter() == null && evals.getActiveGroup() == null) {
        return;
      }
      if (evals.getActiveGroup() != null && evals.getIsObserverMode()) return;
    }

    final recent = recentExchange(evals.getMessages(), take: 6);
    if (!timeOnly && evals.getActiveCharacter() == null) {
      return;
    }
    final charName = evals.getActiveCharacter()?.name ?? '';

    await evals.timeService.evaluateTimeProgressAndPostureIfNeeded(
      charName: charName,
      recent: recent,
      shortTermTierName: evals.relationshipService.shortTermTierName,
      onChunk: onChunk,
      fireLLMEval: evals.fireLLMEval,
      stripThinkBlocks: evals.stripThinkBlocks,
      extractJsonBool: evals.extractJsonBool,
      setSpatialStance: evals.relationshipService.setSpatialStance,
      getCurrentSpatialStance: () => evals.relationshipService.spatialStance,
      getCharacterEmotion: evals.getCharacterEmotion,
      getEmotionIntensity: evals.getEmotionIntensity,
      timeOnly: timeOnly,
      postureOnly: postureOnly,
      skipClockAdvance: skipClockAdvance,
      skipTodayEval: skipTodayEval,
      sceneMovesAllowed: sceneMovesAllowed,
    );
  }

  Future<void> evaluateNarrativeCall({void Function(String)? onChunk}) async {
    if (!evals.getRealismEnabled()) return;
    if (evals.getActiveCharacter() == null && evals.getActiveGroup() == null) {
      return;
    }
    if (evals.getActiveGroup() != null && evals.getIsObserverMode()) return;
    final recent = recentExchangeThroughLastUser(evals.getMessages(), take: 4, group: evals.getActiveGroup() != null);
    if (evals.getActiveCharacter() == null) {
      return;
    }
    final char = evals.getActiveCharacter()!;
    final charName = char.name;
    final userName = evals.getUserName();
    final primary = evals.getPrimaryObjective();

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
      emotionCause: evals.getEmotionCause?.call() ?? '',
      emotionHeldTurns: evals.getEmotionHeldTurns?.call() ?? 0,
    );
    final openGoals = [for (final o in evals.getActiveObjectives()) o.objective];
    final recentEnded = await evals.getRecentEndedObjectives?.call() ?? const <String>[];
    String buildPrompt({required bool toolsMode}) => RealismPromptBuilder.narrativeEvalPrompt(
      charName: charName,
      userName: userName,
      dossier: dossier,
      standing: standing,
      preferences: evals.getPreferences?.call() ?? '',
      recent: recent,
      primaryObjective: primary?.objective,
      ambitions: evals.getAmbitions?.call() ?? const [],
      openGoals: openGoals,
      recentEnded: recentEnded,
      toolsMode: toolsMode,
    );
    final prompt = buildPrompt(toolsMode: false);

    try {
      final raw = await support.fireEval(toolName: kNarrativeTool, tools: kJudgeEvalTools, buildPrompt: buildPrompt, onChunk: onChunk);
      if (raw == null) return;
      var text = evals.stripThinkBlocks(raw).isNotEmpty ? evals.stripThinkBlocks(raw) : raw;
      if (batch.active) {
        batch.pending.add({
          'kind': 'narrative',
          'raw': text,
          'prompt': prompt,
          'scene': recent,
          'injections': {'personality': dossier},
        });
        return;
      }

      final effectiveText = await support.verifyAndApply(
        evalKind: 'narrative',
        textAfterStrip: text,
        promptUsed: prompt,
        sceneForContext: recent,
        injections: {'personality': dossier},
      );
      text = effectiveText; // rebind for downstream (no other code change)

      await support.applyNarrativeResults(text);
    } catch (e) {
      debugPrint('[Realism:Narrative] Failed: $e');
    }
  }
}
