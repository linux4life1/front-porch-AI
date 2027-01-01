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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/services.dart';

import '../growth_bb_link.dart';
import '../growth_bb_pass.dart';
import '../growth_boons_bogies.dart';

import '../growth_ops.dart';
import '../growth_physics.dart';
import '../growth_prompt.dart';
import '../growth_review.dart';
import '../growth_store.dart';
import '../journal_ops.dart';
import '../pass_support.dart';
import '../tool_eval_spec.dart';

class GrowthExchange {
  final ToolTransportProbe probe;
  final Future<String?> Function(String prompt) fireLLMEval;
  final Object fireToolEval;
  final bool Function() getPreferTextEvals;
  final int Function() getPassEpoch;
  final String Function(String) stripThinkBlocks;
  final String Function() getBackendIdentity;
  final String Function() getUserName;
  final String Function() getRecap;

  final bool Function() getBoonsBogiesEnabled;

  GrowthExchange({
    required this.probe,
    required this.fireLLMEval,
    required this.fireToolEval,
    required this.getPreferTextEvals,
    required this.getPassEpoch,
    required this.stripThinkBlocks,
    required this.getBackendIdentity,
    required this.getUserName,
    required this.getRecap,
    this.getBoonsBogiesEnabled = boonsBogiesOff,
  });

  Future<GrowthPassReply?> run({
    required CharacterCard owner,
    required List<GrowthRingData> activeRings,
    required List<JournalMemoryData> journalCards,
    required List<ChatMessage> window,
    required int windowStart,
    required String legacyBlob,
    required int startedEpoch,
    bool bbOn = true,
    SpeakerHistory? speakerHistory,
  }) async {
    final boonsBogies = bbOn && getBoonsBogiesEnabled();
    String prompt({required bool toolsMode}) => buildGrowthPrompt(
      ownerName: owner.name,
      userName: getUserName(),
      // The base is capped. A long physical description must not push
      // the personality out of the comparison with proposed traits.
      basePersonality: [
        if (owner.personality.isNotEmpty) owner.personality,
        if (owner.description.isNotEmpty) owner.description,
      ].join('\n'),
      recap: speakerHistory?.recap ?? getRecap(),
      visiblePosition: speakerHistory?.canCite,
      activeRings: activeRings,
      journalCards: journalCards,
      window: window,
      windowStart: windowStart,
      legacyBlob: legacyBlob,
      toolsMode: toolsMode,
      boonsBogies: boonsBogies,
    );

    final backend = getBackendIdentity();
    if (probe.shouldFireTools(backend, preferTextEvals: getPreferTextEvals())) {
      LlmToolResponse? resp;
      var transportFailure = false;
      try {
        resp = await invokeToolEval(
          fireToolEval,
          ToolEvalSpec(
            prompt: prompt(toolsMode: true),
            tools: [...kGrowthTools, if (boonsBogies) kGrowthCopeTool],
            maxLength: kProseToolMaxTokens,
            repeatPenalty: kProseToolRepeatPenalty,
          ),
        );
      } catch (e) {
        debugPrint('[Growth] Tools attempt failed in transport: $e');
        transportFailure = isToolTransportFailure(e);
      }
      if (resp != null) {
        if (resp.calls.isNotEmpty) probe.markSupported(backend);
        var reply = (ops: parseGrowthToolCalls(resp.calls), copes: parseGrowthToolCopes(resp.calls));
        if (reply.ops.isEmpty && reply.copes.isEmpty && resp.text.trim().isNotEmpty) {
          reply = _parseTags(resp.text);
        }
        if (reply.ops.isNotEmpty || reply.copes.isNotEmpty) return reply;
        if (resp.calls.isNotEmpty) {
          return kEmptyGrowthReply;
        }
        if (resp.isUnusableNativeToolCall) {
          probe.noteInconclusive(backend);
          return null;
        }
        if (resp.text.trim().isNotEmpty) {
          probe.markXmlOnly(backend);
          debugPrint('[Growth] Tools unavailable on $backend — using XML');
        } else {
          probe.noteInconclusive(backend);
        }
      } else {
        probe.noteInconclusive(backend);
        if (!transportFailure) {
          debugPrint('[Growth] Tools inconclusive on $backend — XML this round');
        }
      }
    }

    if (getPassEpoch() != startedEpoch) return null;
    final raw = await fireLLMEval(prompt(toolsMode: false));
    if (raw == null || raw.trim().isEmpty) return null;
    return _parseTags(raw);
  }

  GrowthPassReply _parseTags(String raw) {
    final text = stripThinkBlocks(raw);
    return (ops: parseGrowthOps(text), copes: parseGrowthCopes(text));
  }
}

List<GrowthProposedOp> resolveGrowthOps(
  List<GrowthOp> ops,
  List<GrowthRingData> activeRings, {
  required bool distillMode,
  required bool boonsBogies,
  required bool Function(List<int> positions) ownerActed,
  required String ownerName,
  required String Function() getUserName,
  required List<ChatMessage> Function() getMessages,
  required int Function() getGrowthInterval,
  int windowStart = 0,
  int windowLength = 0,
  bool rewound = false,
  Set<String>? intervalHeld,
}) {
  String named(String text) => resolveGrowthMacros(text, charName: ownerName, userName: getUserName());
  bool evidenced(List<int> positions) {
    final messages = getMessages();
    return positions.isNotEmpty &&
        positions.every(
          (p) =>
              p >= windowStart &&
              p < windowStart + windowLength &&
              p < messages.length &&
              messages[p].characterId != '__director__',
        );
  }

  final resolved = <GrowthProposedOp>[];
  for (final op in ops) {
    switch (op.action) {
      case GrowthOpAction.add:
        // Ordinary rings can use the end of the window for invalidation.
        // A milestone must never present that fallback as model evidence.
        if (boonsBogies &&
            !distillMode &&
            (op.category == 'skill' ||
                op.category == BoonsBogies.kCategoryBogey) &&
            !evidenced(op.sourcePositions)) {
          continue;
        }
        final cites = passAuthoredReceipts(op.sourcePositions, windowStart: windowStart, windowLength: windowLength);
        resolved.add(
          GrowthProposedOp(
            action: op.action,
            text: named(op.text),
            category: op.category,
            sourcePositions: cites,
            seedStrength: distillMode ? GrowthPhysics.kDistillSeedStrength : GrowthPhysics.kNewRingStrength,
            linkedBoonId: BoonLink.boonIdForHandle(op.linkHandle, category: op.category, shown: activeRings),
          ),
        );
        break;
      case GrowthOpAction.reinforce:
      case GrowthOpAction.revise:
      case GrowthOpAction.retire:
        final handle = op.handle;
        if (handle == null || handle < 1 || handle > activeRings.length) {
          continue;
        }
        final ring = activeRings[handle - 1];
        if (op.action == GrowthOpAction.retire && ring.pinned) continue;
        if (op.action == GrowthOpAction.reinforce) {
          if (rewound) continue;
          if (BoonsBogies.isBoonOrBogey(ring) &&
              (!evidenced(op.sourcePositions) ||
                  !ownerActed(op.sourcePositions))) {
            continue;
          }
          final had = GrowthStore.receiptsOf(ring).toSet();
          final freshCite = op.sourcePositions.any((position) => !had.contains(position));
          if (!freshCite) continue;
          if (had.isNotEmpty) {
            var newest = 0;
            for (final position in had) {
              if (position > newest) newest = position;
            }
            var cited = newest;
            for (final position in op.sourcePositions) {
              if (position > cited) cited = position;
            }
            final messages = getMessages();
            var userTurns = 0;
            final end = cited >= messages.length ? messages.length - 1 : cited;
            for (var i = newest + 1; i <= end; i++) {
              if (messages[i].isUser) userTurns++;
            }
            if (userTurns < getGrowthInterval()) {
              intervalHeld?.add(ring.id);
              continue;
            }
          }
        }
        resolved.add(GrowthProposedOp(action: op.action, ringId: ring.id, oldContent: ring.content, text: named(op.text), sourcePositions: op.sourcePositions));
        break;
    }
  }
  return resolved;
}
