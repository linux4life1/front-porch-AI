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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_defaults.dart';

bool _postGenAbortRequested = false;

class TurnProgress {
  TurnProgress(this.notify, {required bool Function() busyElsewhere}) : _busyElsewhere = busyElsewhere;

  final void Function() notify;

  final bool Function() _busyElsewhere;

  bool isGenerating = false;

  int _postGeneratingHolds = 0;

  bool get isPostGenerating => _postGeneratingHolds > 0;

  void holdPostGenerating() => _postGeneratingHolds++;

  void releasePostGenerating() {
    assert(_postGeneratingHolds > 0, 'release without a matching hold');
    if (_postGeneratingHolds > 0) _postGeneratingHolds--;
  }

  bool answeringUnansweredLine = false;

  bool cancelRequested = false;

  int generationEpoch = 0;

  bool get postGenAbortRequested => _postGenAbortRequested;
  set postGenAbortRequested(bool v) => _postGenAbortRequested = v;

  bool get isTurnBusy => isGenerating || isPostGenerating || _busyElsewhere();

  bool get isSettlingTurn => isPostGenerating;

  double generationProgress = 0.0;
  int tokensGenerated = 0;
  int maxTokens = 0;
  DateTime? generationStartTime;
  GenerationPhase generationPhase = GenerationPhase.idle;

  DateTime? prefillStartTime;

  int prefillPromptTokens = 0;

  Map<String, dynamic>? lastPerfData;

  /// Presentation of the reply currently publishing live tokens.
  bool streamingScenarioProse = false;

  final List<String> tokenBuffer = [];
  Timer? drainTimer;
  int displayedTokenCount = 0;

  final List<DateTime> tokenTimestamps = [];

  DateTime _lastStreamNotify = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _streamNotifyTimer;

  final StreamController<String> tokenBroadcast = StreamController<String>.broadcast();

  final StreamController<String> sentenceBroadcast = StreamController<String>.broadcast();

  String sentenceBuffer = '';

  void publishReplyText(String text, {String? speech}) {
    if (text.isNotEmpty) tokenBroadcast.add(text);
    final spoken = speech ?? text;
    if (spoken.isEmpty) return;
    sentenceBuffer = drainCompleteSentences(
      sentenceBuffer + spoken,
      sentenceBroadcast.add,
    );
  }

  /// Publish finalized Scenario prose, excluding the saved part of a continuation.
  void finishScenarioReply(String visibleReply, String visiblePrefix) {
    final accepted = visibleReply.startsWith(visiblePrefix)
        ? visibleReply.substring(visiblePrefix.length)
        : '';
    publishReplyText(accepted);
    finishReplyStream();
  }

  void finishReplyStream() {
    tokenBroadcast.add('__DONE__');
    if (sentenceBuffer.trim().isNotEmpty) {
      sentenceBroadcast.add(sentenceBuffer.trim());
      sentenceBuffer = '';
    }
    sentenceBroadcast.add('__DONE__');
  }

  double get prefillElapsedSeconds => prefillStartTime != null ? DateTime.now().difference(prefillStartTime!).inMilliseconds / 1000.0 : 0.0;

  double get tokensPerSecond {
    if (tokenTimestamps.length < 2) return 0.0;
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(seconds: 3));
    final recent = tokenTimestamps.where((t) => t.isAfter(cutoff)).length;
    if (recent < 2) {
      if (generationStartTime == null || tokensGenerated == 0) return 0.0;
      final elapsed = now.difference(generationStartTime!).inMilliseconds / 1000.0;
      return elapsed > 0 ? tokensGenerated / elapsed : 0.0;
    }
    final windowStart = tokenTimestamps.where((t) => t.isAfter(cutoff)).first;
    final windowElapsed = now.difference(windowStart).inMilliseconds / 1000.0;
    return windowElapsed > 0 ? recent / windowElapsed : 0.0;
  }

  void notifyStreamListeners() {
    if (_streamNotifyTimer != null) return; // trailing notify already queued
    final elapsed = DateTime.now().difference(_lastStreamNotify);
    if (elapsed >= kStreamNotifyInterval) {
      _notifyStreamTick();
    } else {
      _streamNotifyTimer = Timer(kStreamNotifyInterval - elapsed, () {
        _streamNotifyTimer = null;
        _notifyStreamTick();
      });
    }
  }

  void _notifyStreamTick() {
    _lastStreamNotify = DateTime.now();
    StreamTickNotify.run(notify);
  }

  void cancelStreamNotifyThrottle() {
    _streamNotifyTimer?.cancel();
    _streamNotifyTimer = null;
  }
}
