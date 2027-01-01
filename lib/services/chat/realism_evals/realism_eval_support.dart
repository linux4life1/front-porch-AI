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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/objective_proposal_gate.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/realism_evals.dart';
import 'package:front_porch_ai/services/chat/realism_evals/heat_apply.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';
import 'package:front_porch_ai/services/chat/realism_snapshot.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/chat/realism_verification.dart';
import 'package:front_porch_ai/services/chat/today_line_tag.dart';

class RealismEvalSupport {
  final RealismEvals evals;

  RealismEvalSupport(this.evals);

  Future<void> applyEmotionalResults(String text, {required bool applyArousal, AcceptedMood? accept}) async {
    if (evals.isEvalCancelled()) return;
    final emotionMatch = RegExp(r'"emotion"\s*:\s*"([^"]+)"').firstMatch(text);
    final intensityMatch = RegExp(
      r'"emotion_intensity"\s*:\s*"([^"]+)"',
    ).firstMatch(text);
    if (emotionMatch != null) {
      final causeMatch = RegExp(
        r'"emotion_cause"\s*:\s*"([^"]*)"',
      ).firstMatch(text);
      final changeMatch = RegExp(
        r'"emotion_change"\s*:\s*"?([A-Za-z]+)"?',
      ).firstMatch(text);
      final stored = MoodState(
        label: evals.getCharacterEmotion(),
        intensity: evals.getEmotionIntensity(),
        cause: evals.getEmotionCause?.call() ?? '',
        held: evals.getEmotionHeldTurns?.call() ?? 0,
      );
      final next = applyMoodJudge(
        stored: stored,
        judged: MoodJudgeResult(
          label: emotionMatch.group(1)!.toLowerCase().trim(),
          intensity: intensityMatch?.group(1)?.toLowerCase().trim() ?? '',
          cause: causeMatch?.group(1),
          change: parseMoodChange(changeMatch?.group(1)),
        ),
      );
      evals.setCharacterEmotion(next.label);
      evals.setEmotionIntensity(next.intensity);
      evals.setEmotionCause?.call(next.cause);
      evals.setEmotionHeldTurns?.call(next.held);
      accept?.call(stored, next, text);
    } else if (intensityMatch != null) {
      evals.setEmotionIntensity(intensityMatch.group(1)!.toLowerCase().trim());
    }
    evals.noteSceneRead?.call(intensityMatch?.group(1)?.toLowerCase().trim() ?? '');

    if (applyArousal && evals.nsfwService.nsfwCooldownEnabled) {
      final arDelta = evals.extractJsonInt(text, 'arousal_delta');
      var arousalDelta = 0;
      if (arDelta != null) {
        arousalDelta = evals.nsfwService.applyEvalArousalDelta(arDelta.clamp(kMinArousalDelta, kMaxArousalDelta));
        if (arousalDelta != 0) {
          var pending = evals.getPendingRealismMetadata() ?? {};
          pending['arousal_delta'] = arousalDelta;
          _putArousalReason(pending, text);
          evals.setPendingRealismMetadata(pending);
        }
      }
      _applyHeat(text, arousalDelta);
    }
  }

  void _applyHeat(String text, int lustDelta) {
    final pending = evals.getPendingRealismMetadata() ?? {};
    final landed = applyJudgedHeat(evals.nsfwService, text, lustDelta: lustDelta, pending: pending);
    if (landed != 0) evals.setPendingRealismMetadata(pending);
  }

  Future<void> applyNarrativeResults(String text) async {
    if (evals.isEvalCancelled()) return;
    String fixationRaw = '';
    String objectiveRaw = '';
    String servesRaw = '';
    try {
      final noFence = text.replaceAll(RegExp(r'```(?:json)?\s*|\s*```', dotAll: true), ' ').trim();
      final si = noFence.indexOf('{');
      final ei = noFence.lastIndexOf('}');
      if (si >= 0 && ei > si) {
        final obj = jsonDecode(noFence.substring(si, ei + 1));
        if (obj is Map) {
          if (obj['fixation_topic'] != null) {
            fixationRaw = obj['fixation_topic'].toString().trim();
          }
          if (obj['proposed_objective'] != null) {
            objectiveRaw = obj['proposed_objective'].toString().trim();
          }
          if (obj['serves_ambition'] != null) {
            servesRaw = obj['serves_ambition'].toString().trim();
          }
        }
      }
    } catch (_) {
      /* no-op */
    }
    if (fixationRaw.isEmpty) {
      fixationRaw = evalJsonString(text, 'fixation_topic')?.trim() ?? '';
    }
    evals.relationshipService.updateFixationFromEvalResult(fixationRaw.isNotEmpty ? fixationRaw : '');

    if (objectiveRaw.isEmpty) {
      objectiveRaw = evalJsonString(text, 'proposed_objective')?.trim() ?? '';
    }
    if (servesRaw.isEmpty) {
      final m3 = RegExp('"serves_ambition"\\s*:\\s*"?([^",}]*)"?', dotAll: true).firstMatch(text);
      servesRaw = m3?.group(1)?.trim() ?? '';
    }
    await applyObjectiveProposal(objectiveRaw, servesRaw, text);
  }

  Future<void> applyObjectiveProposal(String objectiveRaw, String servesRaw, String fullText) async {
    if (!(evals.getObjectivesEnabled?.call() ?? true)) return;
    final raw = objectiveRaw.trim();
    final active = evals.getActiveObjectives();
    final verdict = decideObjectiveProposal(
      raw: raw,
      openGoalTexts: [for (final o in active) o.objective],
      hasPrimary: evals.getPrimaryObjective() != null,
      secondaryCount: active.where((o) => !o.isPrimary).length,
      cap: evals.getSideQuestCap?.call() ?? 1 << 30,
      cooldownActive: evals.isSideQuestCooldownActive?.call() ?? false,
      todayCollision: TodayLineTag.proposedCollidesWithToday(raw, fullText),
      ignore: evals.getObjectiveIgnoreTokens?.call() ?? const {},
    );
    if (!verdict.accepted) {
      if (verdict.reason != ObjectiveProposalReason.none) {
        debugPrint('[Realism] Proposed goal declined (${verdict.reason.name}): $raw');
      }
      return;
    }
    debugPrint(
      '[Realism] Goal taken up: $raw '
      '(${verdict.primary ? "main — slot free" : "side"})',
    );
    await evals.setObjective(
      raw,
      isPrimary: verdict.primary,
      autoGenerateTasks: true,
      servedAmbition: RealismPromptBuilder.resolveServedAmbition(servesRaw, evals.getAmbitions?.call() ?? const []),
    );
  }

  Future<String?> fireEval({
    required String toolName,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
    void Function(String)? onChunk,
  }) => fireStructuredEval(
    probe: evals.probe,
    backendIdentity: evals.getBackendIdentity(),
    debugLabel: toolName,
    tools: tools,
    buildPrompt: buildPrompt,
    callToText: (resp) => realismToolCallToJson(toolName, resp.calls),
    fireToolEval: evals.fireToolEval,
    fireTextEval: evals.fireLLMEval,
    isCancelled: evals.isEvalCancelled,
    onChunk: onChunk,
    toolChoice: toolName,
    getPreferTextEvals: evals.getPreferTextEvals,
  );

  Future<String> verifyAndApply({
    required String evalKind,
    required String textAfterStrip,
    required String promptUsed,
    required String sceneForContext,
    Map<String, String>? injections,
  }) async {
    if (evals.verifyRealismOutput == null) return textAfterStrip;

    final char = evals.getActiveCharacter();
    final verifOn =
        (evals.getActiveGroup()?.realismVerificationEnabled ?? char?.frontPorchExtensions?.realismVerificationEnabled ?? false) &&
        evals.getRealismEnabled() &&
        (evals.getActiveGroup() == null || !evals.getIsObserverMode());
    if (!verifOn) return textAfterStrip;

    try {
      final vres = await evals.verifyRealismOutput!(
        evalKind: evalKind,
        rawOutput: textAfterStrip,
        sceneResponse: sceneForContext,
        preState: evals.captureRealismState(),
        activeChar: evals.getActiveCharacter(),
        activeGroup: evals.getActiveGroup(),
        recentMessages: evals.getMessages(),
        promptText: promptUsed,
        injections: injections ?? const <String, String>{},
        strictnessOverride: null, // leaf uses live cb inside verifier
        maxPassesOverride: null,
      );
      if (vres.status.isNotEmpty) {
        final current = (evals.getPendingRealismMetadata() ?? <String, dynamic>{});
        current[RealismVerification.kMetaKey] = vres.toMetadata();
        evals.setPendingRealismMetadata(current);
        debugPrint('[Realism:Verifier] Attached to pending for kind=$evalKind status=${vres.status} passes=${vres.passes}');
      }
      return vres.correctedRaw ?? textAfterStrip;
    } catch (e) {
      debugPrint('[Realism:Verifier] Wrapper error (passthrough): $e');
      return textAfterStrip;
    }
  }

  void markFeelingsUnscored() {
    if (evals.isEvalCancelled()) return;
    final pending = evals.getPendingRealismMetadata() ?? {};
    for (final key in const ['bond_delta', 'trust_delta', 'bond_reason', 'trust_reason']) {
      pending.remove(key);
    }
    pending[kFeelingsUnscoredMeta] = true;
    evals.setPendingRealismMetadata(pending);
  }

  ({int bondDelta, int trustDelta, int arousalDelta, String bondReason, String trustReason}) parseAndApplyRelationshipDeltas(
    String text, {
    required bool applyArousal,
  }) {
    if (evals.isEvalCancelled()) {
      return (bondDelta: 0, trustDelta: 0, arousalDelta: 0, bondReason: '', trustReason: '');
    }
    final relDelta = evals.extractJsonInt(text, 'relationship_delta');
    int bondDelta = 0;
    if (relDelta != null) {
      bondDelta = relDelta.clamp(kMinRelationshipDelta, kMaxRelationshipDelta);
      evals.relationshipService.applyScoreDelta(bondDelta);
    }

    int trustDelta = 0;
    final trDelta = evals.extractJsonInt(text, 'trust_delta');
    if (relDelta != null || trDelta != null) {
      final pending = evals.getPendingRealismMetadata() ?? <String, dynamic>{};
      pending.putIfAbsent(
        kTrustPreJudge,
        evals.relationshipService.captureTrustState,
      );
      evals.setPendingRealismMetadata(pending);
      evals.relationshipService.noteJudgedTrustTurn();
    }
    if (trDelta != null) {
      trustDelta = trDelta.clamp(kMinTrustDelta, kMaxTrustDelta);
      if (trustDelta != 0) {
        evals.relationshipService.applyTrustDelta(trustDelta);
      }
    }

    int arousalDelta = 0;
    if (applyArousal && evals.nsfwService.nsfwCooldownEnabled) {
      final arDelta = evals.extractJsonInt(text, 'arousal_delta');
      if (arDelta != null) {
        arousalDelta = evals.nsfwService.applyEvalArousalDelta(arDelta.clamp(kMinArousalDelta, kMaxArousalDelta));
      }
      _applyHeat(text, arousalDelta);
    }

    if (relDelta == null && trDelta == null) {
      markFeelingsUnscored();
      if (arousalDelta != 0) {
        final pending = evals.getPendingRealismMetadata() ?? {};
        pending['arousal_delta'] = arousalDelta;
        _putArousalReason(pending, text);
        evals.setPendingRealismMetadata(pending);
      }
      return (bondDelta: 0, trustDelta: 0, arousalDelta: arousalDelta, bondReason: '', trustReason: '');
    }

    var pending = evals.getPendingRealismMetadata() ?? {};
    pending.remove(kFeelingsUnscoredMeta);
    pending['bond_delta'] = bondDelta;
    pending['trust_delta'] = trustDelta;
    if (arousalDelta != 0) {
      pending['arousal_delta'] = arousalDelta;
      _putArousalReason(pending, text);
    }
    evals.setPendingRealismMetadata(pending);

    final rawBondReason = evalJsonString(text, 'bond_reason')?.trim() ?? '';
    final bondReason = rawBondReason.toLowerCase() == 'none' ? '' : rawBondReason;
    if (bondReason.isNotEmpty) {
      var pending = evals.getPendingRealismMetadata() ?? {};
      pending['bond_reason'] = bondReason;
      evals.setPendingRealismMetadata(pending);
    }

    final rawTrustReason = evalJsonString(text, 'trust_reason')?.trim() ?? '';
    final trustReason = rawTrustReason.toLowerCase() == 'none' ? '' : rawTrustReason;
    if (trustReason.isNotEmpty) {
      var pending = evals.getPendingRealismMetadata() ?? {};
      pending['trust_reason'] = trustReason;
      evals.setPendingRealismMetadata(pending);
    }

    return (bondDelta: bondDelta, trustDelta: trustDelta, arousalDelta: arousalDelta, bondReason: bondReason, trustReason: trustReason);
  }

  void _putArousalReason(Map<String, dynamic> pending, String text) {
    final raw = evalJsonString(text, 'arousal_reason')?.trim() ?? '';
    if (raw.isEmpty || raw.toLowerCase() == 'none') {
      pending.remove('arousal_reason');
    } else {
      pending['arousal_reason'] = raw;
    }
  }
}
