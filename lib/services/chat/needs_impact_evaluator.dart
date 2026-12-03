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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/needs_impact_evaluator/needs_impact_bound.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/realism_verification.dart';

class NeedsImpactEvaluator {
  final Future<String?> Function(
    String responseText, {
    void Function(String)? onChunk,
    String? userCritique,
    Map<String, int>? previousDeltas,
    Map<String, int>? currentNeeds,
    bool awayScene,
    Set<String> onlyNeeds,
  })
  evaluateNeedsImpactCall;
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

  final Future<String?> Function(String prompt, {void Function(String)? onChunk})? fireLLMEval;

  final Map<String, dynamic> Function()? getPendingRealismMetadata;
  final void Function(Map<String, dynamic>)? setPendingRealismMetadata;

  final CharacterCard? Function() getActiveCharacter;
  final GroupChat? Function() getActiveGroup;
  final bool Function() getIsObserverMode;
  final String Function() getCurrentSpeakerIdForRealism;
  final bool Function() getIsGroupNonObserverMode;
  final Map<String, int> Function(String charId) getGroupNeeds;
  final void Function(String charId, Map<String, int> needs) setGroupNeeds;
  final List<CharacterCard> Function() getGroupCharacters;
  final String Function(CharacterCard) getCharacterIdFromCard;
  final List<ChatMessage> Function() getMessages;

  final NeedsSimulation needsSimulation;

  final bool Function() getNeedsSimEnabled;
  final bool Function() getRealismEnabled;
  final bool Function() getNeedsModelAuthorityEnabled;

  NeedsImpactEvaluator({
    required this.evaluateNeedsImpactCall,
    this.verifyRealismOutput,
    this.fireLLMEval,
    this.getPendingRealismMetadata,
    this.setPendingRealismMetadata,
    required this.getActiveCharacter,
    required this.getActiveGroup,
    required this.getIsObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getIsGroupNonObserverMode,
    required this.getGroupNeeds,
    required this.setGroupNeeds,
    required this.getGroupCharacters,
    required this.getCharacterIdFromCard,
    required this.getMessages,
    required this.needsSimulation,
    required this.getNeedsSimEnabled,
    required this.getRealismEnabled,
    required this.getNeedsModelAuthorityEnabled,
  });

  String beatNote = '';

  Future<void> evaluateAndApply(String responseText, {bool isAfk = false}) async {
    if (!getNeedsSimEnabled() || !getRealismEnabled() || responseText.trim().isEmpty) {
      return;
    }
    final char = getActiveCharacter();
    if (char == null && getActiveGroup() == null) return;

    try {
      final meta = getPendingRealismMetadata?.call();
      final afkNeeds = meta?['_afk_needs_vector'] as Map<String, int>?;
      if (meta != null) {
        meta.remove('_afk_needs_vector');
        meta.remove('_afk_decay_turns');
      }

      final off = char?.frontPorchExtensions?.needsOff ?? const <String>[];
      final on = needsThatAreOn(NeedsSimulation.needKeys, off);
      if (on.isEmpty) return;
      final noted = beatNote.isEmpty ? responseText : '$beatNote\n\n$responseText';
      final text = await evaluateNeedsImpactCall(
        noted,
        currentNeeds: afkNeeds,
        awayScene: isAfk,
        onlyNeeds: on.toSet(),
      );
      if (text == null) return;

      String effectiveText = text;
      final authority = getNeedsModelAuthorityEnabled();
      final cardVerifEnabled =
          getActiveGroup()?.realismVerificationEnabled ??
          getActiveCharacter()?.frontPorchExtensions?.realismVerificationEnabled ??
          false;
      if (verifyRealismOutput != null && authority && cardVerifEnabled) {
        try {
          final vres = await verifyRealismOutput!(
            evalKind: 'needs_impact',
            rawOutput: text,
            sceneResponse: responseText,
            preState: {
              'needs': {'vector': needsSimulation.vector},
            },
            activeChar: getActiveCharacter(),
            activeGroup: getActiveGroup(),
            recentMessages: getMessages(),
            promptText: 'needs impact (straight deltas at Normal; Director authority on corrections; do not scale)',
            injections: const {},
          );
          if (vres.correctedRaw != null && vres.correctedRaw!.isNotEmpty) {
            effectiveText = vres.correctedRaw!;
          }
          if (vres.status.isNotEmpty) {
            final current = (getPendingRealismMetadata?.call() ?? <String, dynamic>{});
            current[RealismVerification.kMetaKey] = vres.toMetadata();
            setPendingRealismMetadata?.call(current);
            debugPrint(
              '[Realism:Verifier] Needs impact verified (authority) status=${vres.status} passes=${vres.passes}',
            );
          }
        } catch (e) {
          debugPrint('[Realism:Verifier] Needs wrap error (passthrough): $e');
        }
      }

      debugPrint(
        '[Realism:Needs] Raw evaluator response: '
        '${effectiveText.substring(0, effectiveText.length > 300 ? 300 : effectiveText.length)}',
      );
      final deltas = _parseNeedDeltas(effectiveText);
      _boundDeltas(deltas);

      final reason = evalJsonString(effectiveText, 'reason')?.trim();

      final impact = NeedsImpact(
        deltas: deltas,
        reason: (reason != null && reason.toLowerCase() != 'none') ? reason : null,
      );

      needsSimulation.applySceneImpact(impact);
      debugPrint(
        '[Realism:Needs] Applied deltas: $deltas (reason: $reason) '
        'textLen=${responseText.length}',
      );
    } catch (e) {
      debugPrint('[Realism:Needs] evaluateAndApply error: $e');
    }
  }

  Map<String, int> _parseNeedDeltas(String effectiveText) {
    final deltas = <String, int>{};
    Map<String, dynamic> parsed = {};
    try {
      final noFence = effectiveText.replaceAll(RegExp(r'```(?:json)?\s*|\s*```', dotAll: true), ' ').trim();
      final si = noFence.indexOf('{');
      final ei = noFence.lastIndexOf('}');
      if (si >= 0 && ei > si) {
        final obj = jsonDecode(noFence.substring(si, ei + 1));
        if (obj is Map<String, dynamic>) parsed = obj;
      }
    } catch (_) {
      parsed = {};
    }
    for (final k in NeedsSimulation.needKeys) {
      int? d;
      if (parsed.isNotEmpty) {
        final v = parsed['${k}_delta'] ?? parsed[k];
        if (v is num) d = v.toInt();
      }
      d ??= _extractInt(effectiveText, '${k}_delta') ?? _extractInt(effectiveText, k);
      if (d != null) {
        deltas[k] = d;
      }
    }
    return deltas;
  }

  void _boundDeltas(Map<String, int> deltas) =>
      boundSceneNeedDeltas(deltas, ext: getActiveCharacter()?.frontPorchExtensions, vector: needsSimulation.vector);

  int? _extractInt(String text, String key) {
    final re = RegExp('"$key"\\s*:\\s*(-?\\d+)');
    final m = re.firstMatch(text);
    if (m != null) return int.tryParse(m.group(1)!);
    return null;
  }

  Future<bool> reprocessWithUserCritique(
    String responseText,
    Map<String, int> oldDeltas,
    String critique, {
    Set<String> onlyNeeds = const <String>{},
  }) async {
    if (onlyNeeds.isNotEmpty) {
      critique =
          '$critique\n\nScope: reconsider ONLY these needs — '
          '${onlyNeeds.join(', ')}. Leave every other need out of your answer; '
          'their existing values are correct and will be kept.';
    }

    try {
      String? text = await evaluateNeedsImpactCall(
        responseText,
        userCritique: critique,
        previousDeltas: oldDeltas,
        onlyNeeds: onlyNeeds,
      );

      if (text == null || text.trim().isEmpty) {
        debugPrint('[Realism:Needs] reprocess empty response, retrying once...');
        final retryAsk = onlyNeeds.isEmpty
            ? 'Output ONLY the flat JSON now with all seven _delta keys.'
            : 'Output ONLY the flat JSON now with '
                  '${onlyNeeds.map((k) => '${k}_delta').join(', ')}.';
        text = await evaluateNeedsImpactCall(
          responseText,
          userCritique: '$critique $retryAsk',
          previousDeltas: oldDeltas,
          onlyNeeds: onlyNeeds,
        );
      }

      if (text == null || text.trim().isEmpty) return false;

      String effectiveText = text; // already stripped by evaluate path

      final deltas = _parseNeedDeltas(effectiveText);

      if (onlyNeeds.isNotEmpty) {
        deltas.removeWhere((k, _) => !onlyNeeds.contains(k));
      }

      _boundDeltas(deltas);

      if (deltas.isEmpty) {
        debugPrint(
          '[Realism:Needs] reprocess parsed no deltas in scope '
          '${onlyNeeds.isEmpty ? '(all needs)' : onlyNeeds.toList().toString()}'
          '; treating as failure',
        );
        return false;
      }

      final effective = onlyNeeds.isEmpty ? deltas : (Map<String, int>.from(oldDeltas)..addAll(deltas));

      final reason = evalJsonString(effectiveText, 'reason')?.trim();

      final impact = NeedsImpact(
        deltas: effective,
        reason: (reason != null && reason.toLowerCase() != 'none') ? reason : null,
      );

      needsSimulation.applySceneImpact(impact);

      final currentMeta = (getPendingRealismMetadata?.call() ?? <String, dynamic>{});
      currentMeta[RealismVerification.kMetaKey] = {'status': 'Director corrected (manual)', 'passes': 1};
      setPendingRealismMetadata?.call(currentMeta);

      return true;
    } catch (e) {
      debugPrint('[Realism:Needs] reprocessWithUserCritique error: $e');
      return false;
    }
  }
}
