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

import 'package:front_porch_ai/services/prefill_anchors.dart';

class LiveGenProgress {
  static final RegExp _processRe = RegExp(r'Processing Prompt(?:\s*\[[^\]]*\])?\s*\((\d+)\s*/\s*(\d+) tokens\)');
  static final RegExp _generateRe = RegExp(r'Generating\s*\((\d+)\s*/\s*(\d+) tokens\)');

  static final RegExp _lmsProgressRe = RegExp(r'prompt processing progress, n_tokens = (\d+),.*?progress = ([0-9.]+)');

  int promptCurrent = 0;
  int promptTotal = 0;

  int promptConfirmed = 0;

  int? inFlightEnd;

  final PrefillAnchors _anchors = PrefillAnchors();
  int genCurrent = 0;
  int genTotal = 0;
  DateTime? updatedAt;

  int waitingCount = 0;

  String? heldBy;

  String? sourceRequestId;

  double _shownFraction = 0;

  int passEpoch = 0;

  void beginNewPass() {
    genCurrent = 0;
    genTotal = 0;
    _restartPass();
  }

  void _restartPass() {
    promptConfirmed = 0;
    inFlightEnd = null;
    _anchors.clear();
    _shownFraction = 0;
    passEpoch++;
  }

  void _confirm(int done, int? batchEnd, DateTime at) {
    promptConfirmed = done;
    inFlightEnd = batchEnd;
    _anchors.add(done, at);
  }

  void _promptFinished() {
    if (promptTotal > 0) promptCurrent = promptTotal;
    promptConfirmed = promptTotal;
    inFlightEnd = null;
  }

  void reset() {
    promptCurrent = 0;
    promptTotal = 0;
    genCurrent = 0;
    genTotal = 0;
    updatedAt = null;
    waitingCount = 0;
    hintTokensPerSecond = null;
    sourceRequestId = null;
    _restartPass();
    _carry = '';
  }

  double? hintTokensPerSecond;

  String _carry = '';

  void setPromptProgress(int current, int total, {DateTime? now, bool inFlight = false}) {
    if (total <= 0) return;
    final at = now ?? DateTime.now();
    final tolerance = (total * 0.02).ceil().clamp(2, 64);
    final newPass = current < promptCurrent || (total - promptTotal).abs() > tolerance;
    if (newPass) beginNewPass();
    final previous = promptCurrent;
    promptCurrent = current.clamp(0, total);
    promptTotal = total;
    if (!inFlight) {
      _confirm(promptCurrent, null, at);
    } else if (newPass || promptCurrent > previous) {
      _confirm(newPass ? 0 : previous, promptCurrent, at);
    }
    updatedAt = at;
  }

  void setGenProgress(int current, int total, {DateTime? now}) {
    _promptFinished();
    genCurrent = current;
    genTotal = total;
    updatedAt = now ?? DateTime.now();
  }

  bool ingest(String rawChunk, {DateTime? now}) {
    final chunk = _carry + rawChunk;
    var changed = false;
    var lastMatchEnd = 0;
    final at = now ?? DateTime.now();
    final p = _processRe.allMatches(chunk).lastOrNull;
    if (p != null) {
      final afterDecode = genTotal > 0;
      genCurrent = 0;
      genTotal = 0;
      final current = int.parse(p.group(1)!);
      final total = int.parse(p.group(2)!);
      final newPass = afterDecode || current < promptCurrent || total != promptTotal;
      if (newPass) _restartPass();
      final previous = promptCurrent;
      promptCurrent = current;
      promptTotal = total;
      if (newPass || current > previous) {
        _confirm(newPass ? 0 : previous, current > 0 ? current : null, at);
      }
      lastMatchEnd = p.end;
      changed = true;
    }
    final g = _generateRe.allMatches(chunk).lastOrNull;
    if (g != null) {
      _promptFinished();
      genCurrent = int.parse(g.group(1)!);
      genTotal = int.parse(g.group(2)!);
      if (g.end > lastMatchEnd) lastMatchEnd = g.end;
      changed = true;
    }
    final tailStart = lastMatchEnd > chunk.length - 64 ? lastMatchEnd : chunk.length - 64;
    _carry = tailStart >= chunk.length ? '' : chunk.substring(tailStart < 0 ? 0 : tailStart);
    if (changed) updatedAt = at;
    return changed;
  }

  bool ingestLmStudioRuntimeLine(String line, {DateTime? now}) {
    final m = _lmsProgressRe.firstMatch(line);
    if (m == null) return false;
    final tokens = int.parse(m.group(1)!);
    final fraction = double.tryParse(m.group(2)!) ?? 0;
    if (fraction <= 0) return false;
    final total = (tokens / fraction).round();
    setPromptProgress(tokens, total, now: now, inFlight: true);
    return true;
  }

  double? promptFraction({DateTime? now}) {
    if (promptTotal <= 0 || !freshAt(now ?? DateTime.now())) return null;
    return (promptCurrent / promptTotal).clamp(0.0, 1.0);
  }

  bool get isFresh => freshAt(DateTime.now());

  bool freshAt(DateTime now) {
    final at = updatedAt;
    if (at == null) return false;
    final window = inFlightEnd != null ? _inFlightFreshness : const Duration(seconds: 120);
    return now.difference(at) <= window;
  }

  static const _inFlightFreshness = Duration(minutes: 30);

  double? confirmedFraction({DateTime? now}) {
    if (promptFraction(now: now) == null) return null;
    return (promptConfirmed / promptTotal).clamp(0.0, 1.0);
  }

  double? estimatedPromptFraction({double? tokensPerSecond, Duration? requestElapsed, DateTime? now}) {
    final at = now ?? DateTime.now();
    final raw = confirmedFraction(now: at);
    if (raw == null) return null;
    double result;
    if (raw >= 1.0) {
      result = 1.0;
    } else {
      final rate = _rate(tokensPerSecond, requestElapsed, at);
      final from = _anchors.lastAt ?? updatedAt!;
      if (rate == null) {
        result = raw;
      } else {
        final dt = at.difference(from).inMilliseconds / 1000.0;
        final ceiling = inFlightEnd ?? promptTotal;
        final limit = promptConfirmed + 0.9 * (ceiling - promptConfirmed);
        final est = (promptConfirmed + rate * dt).clamp(0, limit).toDouble();
        result = (est / promptTotal).clamp(0.0, 0.99);
      }
    }
    if (result < _shownFraction) return _shownFraction;
    _shownFraction = result;
    return result;
  }

  double? estimatedPromptSecondsLeft({double? tokensPerSecond, Duration? requestElapsed, DateTime? now}) {
    final at = now ?? DateTime.now();
    final raw = confirmedFraction(now: at);
    if (raw == null || raw >= 1.0) return null;
    final rate = _rate(tokensPerSecond, requestElapsed, at);
    if (rate == null) return null;
    final shown = _shownFraction > raw ? _shownFraction : raw;
    return promptTotal * (1 - shown) / rate;
  }

  double? _rate(double? fallback, Duration? requestElapsed, DateTime now) {
    final hint = hintTokensPerSecond;
    if (hint != null && hint > 0) return hint;
    final measured = _anchors.rate;
    if (measured != null && measured > 0) return measured;
    final lastAt = _anchors.lastAt;
    if (requestElapsed != null && lastAt != null && promptConfirmed > 0) {
      final seconds = lastAt.difference(now.subtract(requestElapsed)).inMilliseconds / 1000.0;
      if (seconds > 0) return promptConfirmed / seconds;
    }
    return (fallback != null && fallback > 0) ? fallback : null;
  }
}
