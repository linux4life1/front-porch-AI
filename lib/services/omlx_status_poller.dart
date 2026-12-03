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
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/live_gen_progress.dart';

class OmlxStatusPoller {
  OmlxStatusPoller({required this.isActive});

  final bool Function() isActive;

  final LiveGenProgress progress = LiveGenProgress();

  Timer? _timer;
  String? _adminBase;
  bool _requestInFlight = false;
  bool _wasActive = false;

  bool get isStarted => _timer != null;

  void start(String apiUrl) {
    _adminBase = apiUrl.replaceFirst(RegExp(r'/v1/?$'), '');
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _adminBase = null;
    progress.reset();
  }

  Future<void> _poll() async {
    final base = _adminBase;
    final active = isActive();
    if (active && !_wasActive) progress.reset();
    _wasActive = active;
    if (base == null || !active || _requestInFlight) return;
    _requestInFlight = true;
    try {
      final resp = await http.get(Uri.parse('$base/admin/api/stats')).timeout(const Duration(seconds: 2));
      if (resp.statusCode != 200) return;
      applyOmlxStats(jsonDecode(resp.body), progress);
    } catch (e) {
      debugPrint('[OmlxStatus] poll skipped: $e');
    } finally {
      _requestInFlight = false;
    }
  }
}

void applyOmlxStats(dynamic stats, LiveGenProgress progress) {
  if (stats is! Map) return;
  final activeModels = stats['active_models'];
  if (activeModels is! Map) return;
  final models = activeModels['models'];
  if (models is! List) return;

  final avgPrefill = stats['avg_prefill_tps'];
  if (avgPrefill is num && avgPrefill > 0) {
    progress.hintTokensPerSecond = avgPrefill.toDouble();
  }

  final prefills = <Map>[];
  final gens = <Map>[];
  var waiting = 0;
  for (final m in models) {
    if (m is! Map) continue;
    prefills.addAll((m['prefilling'] as List?)?.whereType<Map>() ?? const []);
    gens.addAll((m['generating'] as List?)?.whereType<Map>() ?? const []);
    waiting += (m['waiting'] as List?)?.length ?? 0;
  }

  progress.waitingCount = waiting;

  Map? entryFor(List<Map> list, String? id) =>
      id == null ? null : list.where((e) => e['request_id']?.toString() == id).firstOrNull;

  Map? prefill = entryFor(prefills, progress.sourceRequestId);
  Map? generating = entryFor(gens, progress.sourceRequestId);
  if (prefill == null && generating == null) {
    prefill = prefills.firstOrNull;
    generating = prefill == null ? gens.firstOrNull : null;
    final previous = progress.sourceRequestId;
    final next = ((prefill ?? generating)?['request_id'])?.toString();
    if (next != null && previous != null && next != previous) {
      progress.beginNewPass();
    }
    progress.sourceRequestId = next;
  }

  if (prefill != null) {
    final speed = (prefill['speed'] as num?)?.toDouble();
    if (speed != null && speed > 0) progress.hintTokensPerSecond = speed;
    final processed = (prefill['processed'] as num?)?.toInt() ?? 0;
    final total = (prefill['total'] as num?)?.toInt() ?? 0;
    if (total > 0) progress.setPromptProgress(processed, total);
    return;
  }
  if (generating != null) {
    final promptTokens = (generating['prompt_tokens'] as num?)?.toInt() ?? 0;
    if (promptTokens > 0) {
      progress.setPromptProgress(promptTokens, promptTokens);
    }
    progress.setGenProgress(
      (generating['generated_tokens'] as num?)?.toInt() ?? 0,
      (generating['max_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}
