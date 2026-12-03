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

import 'package:front_porch_ai/services/system_role/system_role_measure.dart';

export 'package:front_porch_ai/services/system_role/system_role_measure.dart'
    hide SystemRoleProbeRun, measureSystemRole, systemRoleProbePromptTokens;

class SystemRoleProbe {
  SystemRoleProbe({this.retryBackoff = kSystemRoleProbeRetryBackoff});

  final Duration retryBackoff;

  final Map<String, bool> _verdicts = {};

  final Map<String, SystemRoleProbeRun> _runs = {};

  final Set<String> _exhausted = {};

  static final SystemRoleProbe instance = SystemRoleProbe();

  bool isSystemDropped(String backendIdentity) => _verdicts[backendIdentity] == false;

  @visibleForTesting
  bool? verdictFor(String backendIdentity) => _verdicts[backendIdentity];

  void reset(String backendIdentity) {
    _runs.remove(backendIdentity)?.cancel();
    _exhausted.remove(backendIdentity);
    _verdicts.remove(backendIdentity);
  }

  Future<void> ensureProbed({
    required String baseUrl,
    required String identity,
    Future<int?> Function(Future<int?> Function() body)? runExclusive,
    void Function(String message)? log,
  }) async {
    if (identity.isEmpty ||
        _verdicts.containsKey(identity) ||
        _exhausted.contains(identity) ||
        _runs.containsKey(identity)) {
      return;
    }
    final run = SystemRoleProbeRun();
    _runs[identity] = run;
    try {
      Future<int?> arm(String system, String user) {
        Future<int?> body() => systemRoleProbePromptTokens(baseUrl, run, system, user);
        return runExclusive == null ? body() : runExclusive(body);
      }

      for (var attempt = 1; attempt <= kSystemRoleProbeMaxAttempts; attempt++) {
        if (attempt > 1) {
          await Future<void>.delayed(retryBackoff * (attempt - 1));
          if (run.cancelled) return;
        }
        final verdict = await measureSystemRole(identity, attempt, arm);
        if (run.cancelled) return;
        if (verdict == null) continue;
        _verdicts[identity] = verdict;
        if (!verdict) {
          log?.call(
            "This model's chat template throws system messages away, so the "
            'character card was never reaching the model. Front Porch AI is '
            'now sending the card inside the message instead, which fixes it.',
          );
        }
        return;
      }
      _exhausted.add(identity);
      debugPrint(
        '[SystemRole] Giving up on $identity after '
        '$kSystemRoleProbeMaxAttempts inconclusive attempts — the system '
        'message keeps being sent exactly as it is now. Restarting the '
        'backend measures it again.',
      );
    } finally {
      if (identical(_runs[identity], run)) _runs.remove(identity);
    }
  }

  @visibleForTesting
  void resetForTest() {
    for (final run in _runs.values) {
      run.cancel();
    }
    _runs.clear();
    _verdicts.clear();
    _exhausted.clear();
  }
}
