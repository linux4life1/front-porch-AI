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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_deps.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';

const int kHistoryTrimChunk = 8;

class _HistoryAnchor {
  String? session;
  int dropped = 0;
  int budget = 0;
}

final Expando<_HistoryAnchor> _historyAnchorOf = Expando();

final _macroPattern = RegExp(r'\{\{(\w+)(?:::(.+?))?\}\}');

class PromptHistory {
  PromptHistory(this._d);

  final PromptDeps _d;

  final TokenCountMemo _tokenCountMemo = TokenCountMemo();
  final Map<String, _HistoryAnchor> _speakerAnchors = {};
  String? _speakerAnchorSession;

  ChatSessionState get _session => _d.session;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  KoboldService get _koboldService => _d.services.kobold;

  Future<int> countTokens(String text) => _countTokens(text);

  String formatHistoryLine(ChatMessage m) => m.isPrivateCutaway ? '' : m.toPromptHistoryLine();

  List<String> _promptOrderedLines(List<ChatMessage> messages) => bridgesAfterSkipLines(messages, messages.map(formatHistoryLine).toList());

  Iterable<String> _promptHistoryLines(Iterable<String> lines) => lines.where((l) => l.isNotEmpty);

  // Reorder source indices with the same bridge permutation used for text.
  List<({int index, String text})> _visibleLines(List<ChatMessage> messages, SpeakerHistory view) {
    final order = bridgesAfterSkipLines(messages, [for (var i = 0; i < messages.length; i++) i.toString()]);
    return [
      for (final source in order)
        if (view.isVisible(messages[int.parse(source)]) && messages[int.parse(source)].toPromptHistoryLine().isNotEmpty)
          (index: int.parse(source), text: messages[int.parse(source)].toPromptHistoryLine()),
    ];
  }

  ({String history, int droppedCount}) overflowContinuityHistory({
    List<ChatMessage>? transcript,
    SpeakerHistory? speakerHistory,
  }) {
    final messages = transcript ?? _session.messages;
    if (speakerHistory != null) {
      final start = overflowHistoryStart(messages);
      return (history: _visibleLines(messages, speakerHistory)
          .where((line) => line.index >= start).map((line) => line.text).join('\n'), droppedCount: start);
    }
    if (messages.isEmpty) return (history: '', droppedCount: 0);
    final start = overflowHistoryStart(messages);
    return (history: _promptHistoryLines(
        messages.sublist(start).map(formatHistoryLine)).join('\n'), droppedCount: start);
  }

  int _latestTurnLineCount(List<String> formatted, List<ChatMessage> messages) {
    var n = 0;
    for (var i = latestTurnStart(messages); i < formatted.length; i++) {
      if (formatted[i].isNotEmpty) n++;
    }
    return n;
  }

  String buildChatHistory({List<LoreDepthEntry> depthLore = const [],
    List<ChatMessage>? transcript,
    SpeakerHistory? speakerHistory,
  }) {
    if (speakerHistory != null) {
      final lines = _visibleLines(transcript ?? _session.messages, speakerHistory);
      return spliceDepthLore(lines.map((line) => line.text).toList(), depthLore).join('\n');
    }
    final lines = _promptOrderedLines(transcript ?? _session.messages);
    if (lines.any((l) => _macroPattern.hasMatch(l))) {
      debugPrint('[MacroResolver] ⚠ Unresolved macro detected in chat history');
    }
    return spliceDepthLore(_promptHistoryLines(lines).toList(), depthLore).join('\n');
  }

  Future<({String history, String latestTurn, int droppedCount, int tokenCount})> buildChatHistoryWithBudget(
    int tokenBudget, {
    List<LoreDepthEntry> depthLore = const [],
    bool splitLatestTurn = false,
    List<ChatMessage>? transcript,
    SpeakerHistory? speakerHistory,
  }) async {
    final messages = transcript ?? _session.messages;
    if (messages.isEmpty) {
      return (history: '', latestTurn: '', droppedCount: 0, tokenCount: 0);
    }

    if (speakerHistory != null) {
      return _buildVisibleHistory(messages, speakerHistory, tokenBudget,
        depthLore: depthLore, splitLatestTurn: splitLatestTurn);
    }

    final formatted = _promptOrderedLines(messages);
    final tailCount = splitLatestTurn
        ? _latestTurnLineCount(formatted, messages)
        : 0;
    if (formatted.any((l) => _macroPattern.hasMatch(l))) {
      debugPrint('[MacroResolver] ⚠ Unresolved macro detected in chat history');
    }

    if (tokenBudget <= 0) {
      return (history: formatted.join('\n'), latestTurn: '', droppedCount: 0, tokenCount: 0);
    }

    final included = <String>[];
    final counted = List<int>.filled(formatted.length, 0);
    int usedTokens = 0;
    int droppedCount = 0;

    for (int i = formatted.length - 1; i >= 0; i--) {
      final msgText = formatted[i];
      final msgTokens = await _countTokens(msgText);
      counted[i] = msgTokens;
      if (msgText.isEmpty) {
        continue;
      }
      if (usedTokens + msgTokens > tokenBudget && included.isNotEmpty) {
        droppedCount = i + 1;
        break;
      }
      usedTokens += msgTokens;
      included.insert(0, msgText);
    }

    final anchor = _historyAnchorOf[this] ??= _HistoryAnchor();
    if (anchor.session != _session.currentSessionId || anchor.dropped >= formatted.length) {
      anchor.session = _session.currentSessionId;
      anchor.dropped = 0;
      anchor.budget = tokenBudget;
    } else if (tokenBudget > anchor.budget + (anchor.budget >> 2)) {
      anchor.dropped = 0;
      anchor.budget = tokenBudget;
    } else if (tokenBudget > anchor.budget) {
      anchor.budget = tokenBudget;
    }

    final effectiveDrop = droppedCount > anchor.dropped ? droppedCount : anchor.dropped;
    if (effectiveDrop > 0) {
      final quantized = ((effectiveDrop + kHistoryTrimChunk - 1) ~/ kHistoryTrimChunk) * kHistoryTrimChunk;
      final capped = quantized.clamp(0, formatted.length - 1);
      if (capped > droppedCount) {
        for (int i = droppedCount; i < capped; i++) {
          usedTokens -= counted[i];
        }
        included.removeRange(0, capped - droppedCount);
        droppedCount = capped;
      }
      if (droppedCount > anchor.dropped) {
        debugPrint(
          '[Context] history window advanced to $droppedCount '
          '(prefix re-anchors this turn)',
        );
      }
      anchor.dropped = droppedCount;
    }

    final spliced = spliceDepthLoreSplit(included, depthLore, tailCount: tailCount);

    String history = spliced.body.join('\n');
    if (droppedCount > 0) {
      history = '$kHistoryTruncatedMarker\n$history';
    }

    return (history: history, latestTurn: spliced.tail.join('\n'), droppedCount: droppedCount, tokenCount: usedTokens);
  }

  Future<({String history, String latestTurn, int droppedCount, int tokenCount})>
      _buildVisibleHistory(List<ChatMessage> messages, SpeakerHistory view, int budget, {
    required List<LoreDepthEntry> depthLore,
    required bool splitLatestTurn,
  }) async {
    final split = view.splitShared && depthLore.isEmpty;
    final visible = _visibleLines(messages, view);
    if (visible.isEmpty) {
      return (history: '', latestTurn: '', droppedCount: 0, tokenCount: 0);
    }
    final tailStart = splitLatestTurn ? latestTurnStart(messages) : messages.length;
    if (budget <= 0) {
      return (history: visible.map((line) => line.text).join('\n'),
        latestTurn: '', droppedCount: 0, tokenCount: 0);
    }

    // Keep the current scene in its original display order. Only older
    // material needs a reusable prefix. Anchor the starts of runs, not
    // every line. Use the full audience boundary so the shared labels
    // are identical even for a member who saw none of the intervening rows.
    // Leave two trim chunks in place so a speaker change cannot detach
    // a recent question from its reply.
    final sceneStart = tailStart - 2 * kHistoryTrimChunk;
    bool common(int index) => view.isCommon(messages[index]);
    bool archived(int index) => split && index < sceneStart;
    bool startsPassage(int index) =>
        index == 0 ||
        common(index - 1) != common(index) ||
        (!common(index) && !view.indexVisible(index - 1));
    final lines = [
      for (final line in visible)
        if (archived(line.index) && startsPassage(line.index))
          (index: line.index, text: '[#${line.index}] ${line.text}')
        else
          line,
    ];
    const commonHeader = '[Earlier shared history. # marks the start of a passage.]';
    const privateHeader = '[Personal observations from earlier. Insert by # in the history above. These are not current events.]';
    const sceneHeader = '[Recent conversation in chronological order]';
    const shortHeader = '[Personal observations and subsequent conversation in order]';
    final headingTokens = !split ? 0 : await _countTokens(sceneStart > 0
        ? '$commonHeader\n$privateHeader\n$sceneHeader'
        : shortHeader);
    var first = lines.length;
    var tokens = headingTokens;
    for (var i = lines.length - 1; i >= 0; i--) {
      final count = await _countTokens(lines[i].text);
      if (tokens + count > budget && first < lines.length) break;
      tokens += count;
      first = i;
    }

    // A bridge can swap adjacent source positions. At a display boundary
    // inside that pair, keep the later source position and drop the earlier.
    var dropped = 0;
    if (first > 0) {
      dropped = lines.sublist(first).map((line) => line.index).reduce((a, b) => a < b ? a : b);
      if (lines[first - 1].index > dropped) dropped = lines[first - 1].index;
    }
    if (_speakerAnchorSession != _session.currentSessionId) {
      _speakerAnchors.clear();
      _speakerAnchorSession = _session.currentSessionId;
    }
    final anchor = _speakerAnchors.putIfAbsent(view.speakerId, _HistoryAnchor.new);
    if (anchor.budget == 0 || anchor.dropped >= messages.length) {
      anchor.dropped = 0;
      anchor.budget = budget;
    } else if (budget > anchor.budget + (anchor.budget >> 2)) {
      anchor.dropped = 0;
      anchor.budget = budget;
    } else if (budget > anchor.budget) {
      anchor.budget = budget;
    }
    final effective = dropped > anchor.dropped ? dropped : anchor.dropped;
    if (effective > 0) {
      final quantized = ((effective + kHistoryTrimChunk - 1) ~/ kHistoryTrimChunk) * kHistoryTrimChunk;
      final newest = lines.map((line) => line.index).reduce((a, b) => a > b ? a : b);
      dropped = quantized < newest ? quantized : newest;
      anchor.dropped = dropped;
    }
    final kept = lines.where((line) => line.index >= dropped).toList();
    tokens = headingTokens;
    for (final line in kept) {
      tokens += await _countTokens(line.text);
    }
    // Keep a swapped bridge and user line together in display order.
    final tailIndex = splitLatestTurn ? kept.indexWhere((line) => line.index >= tailStart) : -1;
    final tailCount = tailIndex < 0 ? 0 : kept.length - tailIndex;
    final spliced = spliceDepthLoreSplit(kept.map((line) => line.text).toList(), depthLore, tailCount: tailCount);
    var history = spliced.body.join('\n');
    if (split) {
      final body = kept.take(kept.length - tailCount).toList();
      // Do not divide a bridge and the skip it follows across sections.
      final scene = body.indexWhere((line) => !archived(line.index));
      final older = body.take(scene < 0 ? body.length : scene);
      if (older.isNotEmpty) {
        history = [
          commonHeader,
          for (final line in older)
            if (common(line.index)) line.text,
          privateHeader,
          for (final line in older)
            if (!common(line.index)) line.text,
          sceneHeader,
          if (scene >= 0) for (final line in body.skip(scene)) line.text,
        ].join('\n');
      } else {
        final firstPersonal = body.indexWhere((line) => !common(line.index));
        if (firstPersonal >= 0) {
          final text = body.map((line) => line.text).toList();
          text.insert(firstPersonal, shortHeader);
          history = text.join('\n');
        }
      }
    }
    if (dropped > 0) history = '$kHistoryTruncatedMarker\n$history';
    return (history: history, latestTurn: spliced.tail.join('\n'), droppedCount: dropped, tokenCount: tokens);
  }

  Future<int> _countTokens(String text) async {
    if (text.isEmpty) return 0;
    final kobold = _llmProvider == null || _llmProvider!.isLocal;
    final tag = kobold ? 'kobold' : 'estimate';
    final hit = _tokenCountMemo.lookup(text, tag);
    if (hit != null) return hit;
    final count = kobold ? await _koboldService.countTokens(text) : (text.length / 4).ceil();
    _tokenCountMemo.remember(text, tag, count);
    return count;
  }
}
