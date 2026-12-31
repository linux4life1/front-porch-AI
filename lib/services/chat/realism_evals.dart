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

import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/chat/fused_eval_fire.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/realism_evals/realism_evals.dart';
import 'package:front_porch_ai/services/chat/realism_verification.dart';

export 'package:front_porch_ai/services/chat/realism_prompt_builder.dart'
    show kMinRelationshipDelta, kMaxRelationshipDelta, kMinTrustDelta, kMaxTrustDelta, kMinArousalDelta, kMaxArousalDelta;

typedef AcceptedMood = void Function(MoodState previous, MoodState lead, String text);

const String kFeelingsUnscoredMeta = 'feelings_unscored';

const String kFeelingsUnscoredLabel = 'Feelings not scored this time';
const String kFeelingsUnscoredTip =
    "The model's answer couldn't be read, so bond and trust stayed where "
    'they were. To try again and keep this reply, tap Manual Reprocess and '
    'pick Feelings.';

bool _noMutualOpening() => false;
bool _noPcdActive() => false;

class RealismEvals {
  final Future<String?> Function(String prompt, {void Function(String)? onChunk}) fireLLMEval;

  final FusedTightTextEval? fireTightEval;

  final Object fireToolEval;
  final ToolTransportProbe probe;
  final String Function() getBackendIdentity;
  final bool Function()? getPreferTextEvals;

  final bool Function() isEvalCancelled;

  final String Function(String) stripThinkBlocks;
  final int? Function(String, String) extractJsonInt;
  final bool? Function(String, String) extractJsonBool;

  final CharacterCard? Function() getActiveCharacter;
  final GroupChat? Function() getActiveGroup;
  final bool Function() getIsObserverMode;

  final String Function() getUserName;

  final bool Function() getRealismEnabled;

  final Future<VerificationResult> Function({
    required String evalKind,
    required String rawOutput,
    required String sceneResponse,
    Map<String, dynamic>? preState,
    CharacterCard? activeChar,
    GroupChat? activeGroup,
    List<ChatMessage>? recentMessages,
    String? promptText,
    Map<String, String>? injections,
    int? strictnessOverride,
    int? maxPassesOverride,
  })?
  verifyRealismOutput;

  final RealismBatchCollector _batch = RealismBatchCollector();
  late final RealismEvalSupport _support = RealismEvalSupport(this);
  late final RealismEvalCalls _calls = RealismEvalCalls(evals: this, support: _support, batch: _batch);
  late final RealismEvalOneShot _oneShot = RealismEvalOneShot(evals: this, support: _support, batch: _batch);

  void beginCollectForBatchedVerification() {
    _batch.active = true;
    _batch.pending.clear();
  }

  Future<void> finalizeBatchedRealismVerifications() async {
    _batch.active = false;
  }

  List<Map<String, dynamic>> getCollectedForBatch() => List<Map<String, dynamic>>.from(_batch.pending);

  Future<void> applyBatchResults(Map<String, VerificationResult> results) async {
    final pending = List<Map<String, dynamic>>.from(_batch.pending);
    for (final p in pending) {
      final kind = p['kind'] as String;
      final raw = p['raw'] as String;
      final eff = results[kind]?.correctedRaw ?? raw;
      final accept = p['acceptMood'] as AcceptedMood?;
      switch (kind) {
        case 'relationship':
          _support.parseAndApplyRelationshipDeltas(eff, applyArousal: false);
          break;
        case 'emotional_state':
          await _support.applyEmotionalResults(eff, applyArousal: true, accept: accept);
          break;
        case 'narrative':
          await _support.applyNarrativeResults(eff);
          break;
        case 'oneShot':
          _support.parseAndApplyRelationshipDeltas(eff, applyArousal: true);
          await _support.applyEmotionalResults(eff, applyArousal: false, accept: accept);
          await _support.applyNarrativeResults(eff);
          break;
        default:
          break;
      }
    }
    _batch.pending.clear();
  }

  final List<ChatMessage> Function() getMessages;

  final Map<String, dynamic>? Function() getPendingRealismMetadata;
  final void Function(Map<String, dynamic>?) setPendingRealismMetadata;
  final Map<String, dynamic> Function({Map<String, int>? preTurn}) captureRealismState;

  final String Function() getCharacterEmotion;
  final void Function(String) setCharacterEmotion;
  final String Function() getEmotionIntensity;
  final void Function(String) setEmotionIntensity;

  final String Function()? getEmotionCause;
  final void Function(String)? setEmotionCause;
  final AcceptedMood? Function()? beginMood;
  final int Function()? getEmotionHeldTurns;
  final void Function(int)? setEmotionHeldTurns;

  final void Function(String)? noteSceneRead;

  final RelationshipService relationshipService;
  final NsfwService nsfwService;
  final TimeService timeService;

  final bool Function() getExpressionEnabled;

  final String Function(CharacterCard card) getCharacterDossier;

  final bool Function()? getObjectivesEnabled;
  final Objective? Function() getPrimaryObjective;
  final List<Objective> Function() getActiveObjectives;

  final List<({String text, int progress})> Function()? getAmbitions;

  final String Function()? getPreferences;

  final bool Function()? getPlannerEnabled;

  final bool Function() getMutualOpening;

  final bool Function() getPcdActive;

  final Future<List<String>> Function()? getRecentEndedObjectives;
  final Set<String> Function()? getObjectiveIgnoreTokens;
  final bool Function()? isSideQuestCooldownActive;
  final int Function()? getSideQuestCap;

  final Future<void> Function(String objectiveText, {bool isPrimary, bool autoGenerateTasks, String? servedAmbition}) setObjective;

  RealismEvals({
    required this.fireLLMEval,
    this.fireTightEval,
    required this.fireToolEval,
    required this.probe,
    required this.getBackendIdentity,
    this.getPreferTextEvals,
    required this.isEvalCancelled,
    required this.stripThinkBlocks,
    required this.extractJsonInt,
    required this.extractJsonBool,
    required this.getActiveCharacter,
    required this.getActiveGroup,
    required this.getIsObserverMode,
    required this.getUserName,
    required this.getRealismEnabled,
    required this.getMessages,
    required this.getPendingRealismMetadata,
    required this.setPendingRealismMetadata,
    required this.captureRealismState,
    required this.getCharacterEmotion,
    required this.setCharacterEmotion,
    required this.getEmotionIntensity,
    required this.setEmotionIntensity,
    this.getEmotionCause,
    this.setEmotionCause,
    this.getEmotionHeldTurns,
    this.beginMood,
    this.setEmotionHeldTurns,
    this.noteSceneRead,
    required this.relationshipService,
    required this.nsfwService,
    required this.timeService,
    required this.getExpressionEnabled,
    required this.getCharacterDossier,
    this.getObjectivesEnabled,
    this.getRecentEndedObjectives,
    this.getObjectiveIgnoreTokens,
    this.isSideQuestCooldownActive,
    this.getSideQuestCap,
    required this.getPrimaryObjective,
    required this.getActiveObjectives,
    this.getAmbitions,
    this.getPreferences,
    this.getPlannerEnabled,
    this.getMutualOpening = _noMutualOpening,
    this.getPcdActive = _noPcdActive,
    required this.setObjective,
    this.verifyRealismOutput,
  });

  Future<void> evaluateRelationshipCall({void Function(String)? onChunk}) => _calls.evaluateRelationshipCall(onChunk: onChunk);

  Future<void> evaluateEmotionalStateCall({void Function(String)? onChunk}) => _calls.evaluateEmotionalStateCall(onChunk: onChunk);

  Future<void> evaluatePhysicalStateCall({
    void Function(String)? onChunk,
    bool timeOnly = false,
    bool postureOnly = false,
    bool skipClockAdvance = false,
    bool skipTodayEval = false,
    bool sceneMovesAllowed = true,
  }) => _calls.evaluatePhysicalStateCall(
    onChunk: onChunk,
    timeOnly: timeOnly,
    postureOnly: postureOnly,
    skipClockAdvance: skipClockAdvance,
    skipTodayEval: skipTodayEval,
    sceneMovesAllowed: sceneMovesAllowed,
  );

  Future<void> evaluateNarrativeCall({void Function(String)? onChunk}) => _calls.evaluateNarrativeCall(onChunk: onChunk);

  Future<void> evaluateOneShotCall({void Function(String)? onChunk}) => _oneShot.evaluateOneShotCall(onChunk: onChunk);
}
