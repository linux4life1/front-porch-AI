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
import 'package:front_porch_ai/services/services.dart';

import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import '../journal_ops.dart';
import '../journal_physics.dart';
import '../journal_prompt.dart';
import '../journal_review.dart';
import '../pass_support.dart';
import '../tool_eval_spec.dart';

class JournalExchange {
  final ToolTransportProbe probe;
  final Future<String?> Function(String prompt) fireLLMEval;
  final Object fireToolEval;
  final bool Function() getPreferTextEvals;
  final int Function() getPassEpoch;
  final String Function(String) stripThinkBlocks;
  final String Function() getBackendIdentity;
  final String Function() getUserName;
  final String Function() getRecap;

  JournalExchange({
    required this.probe,
    required this.fireLLMEval,
    required this.fireToolEval,
    required this.getPreferTextEvals,
    required this.getPassEpoch,
    required this.stripThinkBlocks,
    required this.getBackendIdentity,
    required this.getUserName,
    required this.getRecap,
  });

  Future<(List<JournalOp>, String?)?> run({
    required CharacterCard owner,
    required List<JournalMemoryData> cards,
    required List<ChatMessage> window,
    required int windowStart,
    required bool includeRecap,
    required int startedEpoch,
    SpeakerHistory? speakerHistory,
  }) async {
    String prompt({required bool toolsMode}) => buildJournalPrompt(
      ownerName: owner.name,
      userName: getUserName(),
      recap: speakerHistory?.recap ?? getRecap(),
      visiblePosition: speakerHistory?.canCite,
      cards: cards,
      window: window,
      windowStart: windowStart,
      includeRecap: includeRecap,
      toolsMode: toolsMode,
    );

    final backend = getBackendIdentity();
    if (probe.shouldFireTools(backend, preferTextEvals: getPreferTextEvals())) {
      LlmToolResponse? resp;
      var transportFailure = false;
      try {
        resp = await invokeToolEval(
          fireToolEval,
          ToolEvalSpec(prompt: prompt(toolsMode: true), tools: kJournalTools, maxLength: kProseToolMaxTokens, repeatPenalty: kProseToolRepeatPenalty),
        );
      } catch (e) {
        debugPrint('[Journal] Tools attempt failed in transport: $e');
        transportFailure = isToolTransportFailure(e);
      }
      if (resp != null) {
        if (resp.calls.isNotEmpty) probe.markSupported(backend);
        var (ops, recap) = parseJournalToolCalls(resp.calls);
        if (ops.isEmpty && recap == null && resp.text.trim().isNotEmpty) {
          final text = stripThinkBlocks(resp.text);
          ops = parseJournalOps(text);
          recap = includeRecap ? parseRecap(text) : null;
        }
        if (ops.isNotEmpty || recap != null) return (ops, recap);
        if (resp.calls.isNotEmpty) {
          return (const <JournalOp>[], null);
        }
        if (resp.isUnusableNativeToolCall) {
          probe.noteInconclusive(backend);
          return null;
        }
        if (resp.text.trim().isNotEmpty) {
          probe.markXmlOnly(backend);
          debugPrint('[Journal] Tools unavailable on $backend — using XML');
        } else {
          probe.noteInconclusive(backend);
        }
      } else {
        probe.noteInconclusive(backend);
        if (!transportFailure) {
          debugPrint('[Journal] Tools inconclusive on $backend — XML this round');
        }
      }
    }

    if (getPassEpoch() != startedEpoch) return null;
    final raw = await fireLLMEval(prompt(toolsMode: false));
    if (raw == null || raw.trim().isEmpty) return null;
    final text = stripThinkBlocks(raw);
    return (parseJournalOps(text), includeRecap ? parseRecap(text) : null);
  }
}

List<JournalProposedOp> resolveJournalOps(
  List<JournalOp> ops,
  List<JournalMemoryData> cards,
  List<ChatMessage> window,
  int windowStart, {
  required int Function() getCurrentStoryDay,
  required String Function() getCurrentStoryClockIso,
  SpeakerHistory? speakerHistory,
}) {
  final resolved = <JournalProposedOp>[];
  for (final op in ops) {
    switch (op.action) {
      case JournalOpAction.add:
        if (speakerHistory != null &&
            !speakerHistory.validPassReceipts(op.sourcePositions, windowStart, window.length)) {
          continue;
        }
        final cites = passAuthoredReceipts(op.sourcePositions, windowStart: windowStart, windowLength: window.length);
        final stamp = _emotionStamp(cites, window, windowStart, speakerHistory: speakerHistory);
        final date = _dateStamp(cites, window, windowStart, getCurrentStoryDay: getCurrentStoryDay, getCurrentStoryClockIso: getCurrentStoryClockIso, speakerHistory: speakerHistory);
        resolved.add(
          JournalProposedOp(
            action: op.action,
            text: op.text,
            category: op.category,
            emotionLabel: stamp?.$1,
            emotionIntensity: stamp?.$2,
            sourcePositions: cites,
            storyDay: date.$1,
            storyClock: date.$2,
          ),
        );
        break;
      case JournalOpAction.revise:
      case JournalOpAction.retire:
      case JournalOpAction.pin:
        final card = _cardForHandle(cards, op.handle);
        if (card == null) continue;
        if (JournalPhysics.isPassLockedCard(card) && op.action != JournalOpAction.pin) {
          continue;
        }
        resolved.add(JournalProposedOp(action: op.action, cardId: card.id, oldContent: card.content, text: op.text, feeling: op.feeling));
        break;
    }
  }
  return resolved;
}

JournalMemoryData? _cardForHandle(List<JournalMemoryData> cards, int? handle) {
  if (handle == null || handle < 1 || handle > cards.length) return null;
  return cards[handle - 1];
}

(String, String?)? _emotionStamp(List<int> positions, List<ChatMessage> window, int windowStart, {SpeakerHistory? speakerHistory}) {
  (String, String?)? best;
  var bestRank = -1;

  void consider(ChatMessage m) {
    final label = m.activeMetadata?['emotion_label'];
    if (label is! String || label.isEmpty) return;
    final intensity = journalIntensityOf(m);
    final rank = switch (intensity) {
      'strong' => 3,
      'moderate' => 2,
      'mild' => 1,
      _ => 0,
    };
    if (rank > bestRank) {
      bestRank = rank;
      best = (label, intensity);
    }
  }

  for (final pos in positions) {
    final idx = pos - windowStart;
    if (idx >= 0 && idx < window.length) consider(window[idx]);
  }
  if (best == null) {
    for (var i = window.length - 1; i >= 0; i--) {
      if (speakerHistory?.canCite(windowStart + i) == false) continue;
      consider(window[i]);
      if (best != null) break;
    }
  }
  return best;
}

(int?, String?) _dateStamp(
  List<int> positions,
  List<ChatMessage> window,
  int windowStart, {
  required int Function() getCurrentStoryDay,
  required String Function() getCurrentStoryClockIso,
  SpeakerHistory? speakerHistory,
}) {
  (int?, String?)? found;

  void consider(ChatMessage m) {
    final state = m.activeMetadata?['realism_state'];
    if (state is! Map) return;
    final day = (state['dayCount'] as num?)?.toInt();
    final clock = state['storyClock'] as String?;
    if (day == null && clock == null) return;
    found = (day, clock);
  }

  for (final pos in positions.toList()..sort()) {
    final idx = pos - windowStart;
    if (idx >= 0 && idx < window.length) consider(window[idx]);
  }
  if (found == null) {
    for (var i = window.length - 1; i >= 0; i--) {
      if (speakerHistory?.canCite(windowStart + i) == false) continue;
      consider(window[i]);
      if (found != null) break;
    }
  }
  return found ?? (getCurrentStoryDay(), getCurrentStoryClockIso());
}
