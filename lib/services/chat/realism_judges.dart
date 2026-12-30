// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/realism_evals.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/realism_snapshot.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/chat/realism_verification.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/tool_eval_spec.dart';
import 'package:front_porch_ai/services/chat/with_user_eval.dart';
import 'package:front_porch_ai/services/llm_service.dart' show LlmToolResponse;

typedef RealismTextEval =
    Future<String?> Function(
      String prompt, {
      void Function(String)? onChunk,
      double repeatPenalty,
      String label,
    });

class RealismJudges {
  RealismJudges(
    this._scope, {
    required this.realismEvals,
    required this.verifier,
    required this.fireLLMEval,
    required this.fireToolEval,
    required this.toolProbe,
    required this.backendIdentity,
    required this.writePending,
    required this.evalCancelled,
    required this.oneShotActive,
    required this.personaName,
    required this.dispatchStagger,
    this.directing = _notDirecting,
  });

  static bool _notDirecting() => false;

  final RealismScope _scope;
  final RealismEvals Function() realismEvals;
  final RealismVerification Function() verifier;
  final RealismTextEval fireLLMEval;
  final Future<LlmToolResponse?> Function(ToolEvalSpec spec) fireToolEval;
  final ToolTransportProbe toolProbe;
  final String Function() backendIdentity;

  final void Function(Map<String, dynamic>? value) writePending;
  final bool Function() evalCancelled;
  final bool Function() oneShotActive;
  final String Function() personaName;

  final bool Function() directing;

  final Duration dispatchStagger;

  RealismEvals get _realismEvals => realismEvals();
  RealismVerification get _realismVerifier => verifier();
  bool get _realismEnabled => _scope.realismEnabled();
  bool get _realismEvalCancelled => evalCancelled();
  bool get _oneShotActive => oneShotActive();
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  List<ChatMessage> get _messages => _scope.session.messages.where((m) => !m.isPrivateCutaway).toList();
  RelationshipService get _relationshipService => _scope.relationship();
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  void _writePendingRealismMetadata(Map<String, dynamic>? v) => writePending(v);
  String get _evalBackendIdentity => backendIdentity();
  ToolTransportProbe get _toolProbe => toolProbe;
  Future<LlmToolResponse?> _fireToolEval(ToolEvalSpec spec) => fireToolEval(spec);
  void notifyListeners() => _scope.notify();

  Future<bool> _evaluateTrustRepairCall(
    String userExplanation, {
    required bool splitTrust,
    void Function(String)? onChunk,
  }) async {
    if (!_realismEnabled || _activeCharacter == null) return false;
    final charName = _activeCharacter!.name;
    final persona = _activeCharacter!.personality;
    final recentCount = _messages.length < 10 ? _messages.length : 10;
    final history = _messages.reversed.take(recentCount).toList().reversed.map((m) => '${m.sender}: ${m.displayText}').join('\n');

    final prompt =
        'You are evaluating whether $charName should partially restore trust '
        'after a severe breach caused by the previous interaction.\n\n'
        'Character Persona: $persona\n\n'
        'Recent chat history (last ~10 messages):\n$history\n\n'
        'The user\'s trust-repair explanation is: "$userExplanation"\n\n'
        'Evaluate ONLY whether this explanation is convincing given:\n'
        '1. The character\'s personality — are they forgiving, stubborn, paranoid, naive?\n'
        '2. The plausibility of the explanation against the chat history\n'
        '3. Whether the explanation contradicts established facts\n\n'
        'Rules:\n'
        '- trust_recovery: 0 (rejected) to 60 (fully convincing)\n'
        '- Paranoid/skeptical characters: give 0–20 even for good explanations\n'
        '- Forgiving/naive characters: may give 30–60 for plausible explanations\n'
        '- Do NOT give 60 unless the explanation perfectly resolves the breach\n'
        '- "reason" must be 1 short sentence from the character\'s POV\n\n'
        'Respond with ONLY: {"trust_recovery": <0-60>, "verdict": "accepted|partial|rejected", "reason": "<brief>"}\n';

    try {
      debugPrint('[Realism:TrustRepair] Evaluating repair attempt...');
      final raw = await fireLLMEval(
        prompt,
        onChunk: onChunk,
        label: 'trust_repair',
      );
      if (raw == null || _realismEvalCancelled) return false;

      final text = stripEvalThinkBlocks(raw).trim();

      final verdictMatch = RegExp(
        r'"verdict"\s*:\s*"([^"]+)"',
      ).firstMatch(text);

      final parsedRecovery = evalJsonInt(text, 'trust_recovery');
      if (splitTrust && parsedRecovery == null) return false;
      final recovery = (parsedRecovery ?? 0).clamp(0, 60);
      final trustBeforeRepair = _relationshipService.trustLevel;
      final verdict = verdictMatch?.group(1) ?? 'rejected';
      final reason = evalJsonString(text, 'reason') ?? '';

      if (recovery > 0) {
        _relationshipService.applyTrustDelta(recovery);
        debugPrint('[Realism:TrustRepair] $verdict — recovered $recovery → ${_relationshipService.trustLevel} ($reason)');
      } else {
        debugPrint('[Realism:TrustRepair] Rejected — no recovery ($reason)');
      }

      _writePendingRealismMetadata({
        ...?_pendingRealismMetadata,
        if (splitTrust) kTrustPreRepair: trustBeforeRepair,
        'trust_repair_verdict': verdict,
        'trust_repair_recovery': recovery,
        if (reason.isNotEmpty) 'trust_repair_reason': reason,
      });

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Realism:TrustRepair] Failed: $e');
      return false;
    }
  }

  Future<void> _fireStaggeredRealismEvals(void Function(String) onChunk) async {
    await Future.wait([
      _realismEvals.evaluateRelationshipCall(onChunk: onChunk),
      Future.delayed(dispatchStagger, () => _realismEvals.evaluateEmotionalStateCall(onChunk: onChunk)),
      Future.delayed(dispatchStagger * 2, () => _realismEvals.evaluateNarrativeCall(onChunk: onChunk)),
    ]);
  }

  Future<void> runPreGenJudges({required void Function(String) onChunk, String? logSpeakerName}) async {
    if (_relationshipService.pendingTrustRepair) {
      debugPrint(
        '[Realism:Unified] Trust-repair eval'
        '${logSpeakerName != null ? ' for $logSpeakerName' : ''} '
        '+ remaining judges (not a full freeze)',
      );
      final splitTrust = _relationshipService.trustSplitEnabled;
      final beforeRepair = _relationshipService.captureTrustState();
      final canScore = _realismEnabled && _activeCharacter != null;
      if (canScore) {
        final pending = _pendingRealismMetadata ?? <String, dynamic>{};
        pending.putIfAbsent(kTrustPreJudge, () => beforeRepair);
        _writePendingRealismMetadata(pending);
      }
      _relationshipService.consumePendingTrustRepair();
      final userText = _messages
          .lastWhere(
            (m) => m.isUser,
            orElse: () => ChatMessage(text: '', sender: '', isUser: true),
          )
          .text;
      final scored = await _evaluateTrustRepairCall(userText, onChunk: onChunk, splitTrust: splitTrust);
      if (splitTrust && !scored && !_realismEvalCancelled && canScore) {
        await _evaluateTrustRepairCall(userText, onChunk: onChunk, splitTrust: true);
      }
      if (!_realismEvalCancelled) {
        await _runBatchedRealismVerification(() => _fireTrustRepairRemainingEvals(onChunk));
      }
      if (_realismEvalCancelled && splitTrust) {
        _relationshipService.restoreTrustJudgeStateForRevert(beforeRepair);
      }
      return;
    }
    if (_oneShotActive) {
      debugPrint(
        '[Realism:Unified] One-shot eval'
        '${logSpeakerName != null ? ' for $logSpeakerName' : ''}',
      );
      await _realismEvals.evaluateOneShotCall(onChunk: onChunk);
      return;
    }
    debugPrint(
      '[Realism:Unified] 3-call eval + verifier'
      '${logSpeakerName != null ? ' for $logSpeakerName' : ''}',
    );
    await _runBatchedRealismVerification(() => _fireStaggeredRealismEvals(onChunk), logSpeakerName: logSpeakerName);
  }

  Future<void> _fireTrustRepairRemainingEvals(void Function(String) onChunk) async {
    await Future.wait([
      _realismEvals.evaluateEmotionalStateCall(onChunk: onChunk),
      Future.delayed(dispatchStagger, () => _realismEvals.evaluateNarrativeCall(onChunk: onChunk)),
    ]);
  }

  Future<void> _runBatchedRealismVerification(Future<void> Function() fireEvals, {String? logSpeakerName}) async {
    _realismEvals.beginCollectForBatchedVerification();
    await fireEvals();
    await _realismEvals.finalizeBatchedRealismVerifications();
    final collected = _realismEvals.getCollectedForBatch();
    if (collected.isEmpty) return;
    if (logSpeakerName != null) {
      debugPrint(
        '[Realism:Unified] Verifying ${collected.length} eval(s) for '
        '$logSpeakerName',
      );
    }
    final items = collected
        .map(
          (p) => (
            evalKind: p['kind'] as String,
            rawOutput: p['raw'] as String,
            sceneResponse: p['scene'] as String,
            preState: null,
            activeChar: _activeCharacter,
            activeGroup: _activeGroup,
            recentMessages: _messages,
            promptText: p['prompt'] as String?,
            injections: (p['injections'] as Map?)?.cast<String, String>(),
            strictnessOverride: null,
            maxPassesOverride: null,
          ),
        )
        .toList();
    final batchRes = await _realismVerifier.verifyBatch(items);
    await _realismEvals.applyBatchResults(batchRes);

    if (batchRes.isNotEmpty && _realismVerifier.getRealismVerificationEnabled()) {
      final corrected = batchRes.values.where((v) => v.status == 'corrected');
      final passes = batchRes.values.fold<int>(0, (m, v) => v.passes > m ? v.passes : m);
      final reasons = corrected.map((v) => v.reason).where((r) => r.isNotEmpty).join('; ');
      final summary = corrected.isEmpty
          ? VerificationResult.accepted(raw: '', passes: passes)
          : VerificationResult.corrected(raw: '', passes: passes, reason: reasons);
      _pendingRealismMetadata = {...?_pendingRealismMetadata, RealismVerification.kMetaKey: summary.toMetadata()};
    }
  }

  Future<void> runWithUserPass(String reply) async {
    if (!_realismEnabled) return;
    if (reply.trim().isEmpty) return;
    final speaker = _activeCharacter;
    if (speaker == null) return;
    final userName = personaName().trim();
    final verdict = await makeWithUserEval().detect(
      charName: speaker.name,
      userName: userName.isEmpty ? 'the user' : userName,
      reply: clampEvalMessage(reply),
      recentExchange: recentExchange(_messages),
      stance: _relationshipService.spatialStance,
      directing: directing(),
      inGroup: _activeGroup != null,
    );
    _relationshipService.applyWithUserVerdict(verdict);
    debugPrint(
      '[Presence] with_user=$verdict '
      '(glance=${_relationshipService.withUser})',
    );
  }

  WithUserEval makeWithUserEval() => WithUserEval(
    fire: ({required debugLabel, required tools, required buildPrompt}) async {
      return fireStructuredEval(
        probe: _toolProbe,
        backendIdentity: _evalBackendIdentity,
        debugLabel: debugLabel,
        tools: tools,
        buildPrompt: buildPrompt,
        callToText: (resp) => realismToolCallToJson(WithUserEval.kWithUserTool, resp.calls),
        fireToolEval: _fireToolEval,
        toolChoice: WithUserEval.kWithUserTool,
        getPreferTextEvals: () => _scope.realismSettings().preferTextEvals,
        fireTextEval: (p, {onChunk}) => fireLLMEval(p, repeatPenalty: kScalarEvalRepeatPenalty, label: 'with_user'),
      );
    },
  );
}
