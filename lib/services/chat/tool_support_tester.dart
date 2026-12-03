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
// but WITHOUT ANY WARRANTY, without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/tool_eval_spec.dart';
import 'package:front_porch_ai/services/services.dart';

const List<Duration> kToolTestRetryGaps = [Duration.zero, Duration(seconds: 5), Duration(seconds: 15)];

class ToolSupportTester {
  ToolSupportTester({
    required this.probe,
    required this.fireToolEval,
    required this.getBackendIdentity,
    required this.isBackendReady,
    required this.isBusy,
    required this.onNotify,
    this.workerLaneReadyForPing,
    this.onForcedRetest,
    this.fetchMetadataToolVerdict,
    this.retryGaps = kToolTestRetryGaps,
    this.now = DateTime.now,
    this.modelKnown = _always,
  });

  final ToolTransportProbe probe;
  final Object fireToolEval;
  final String Function() getBackendIdentity;
  final bool Function() isBackendReady;

  final bool Function() isBusy;

  final bool Function()? workerLaneReadyForPing;
  final VoidCallback onNotify;
  final VoidCallback? onForcedRetest;

  final Future<bool?> Function()? fetchMetadataToolVerdict;

  final List<Duration> retryGaps;
  final DateTime Function() now;

  final bool Function() modelKnown;

  static bool _always() => true;

  Timer? _retryTimer;
  bool _testing = false;
  bool _disposed = false;
  bool _checkedThisRun = false;
  String _lastAutoTestedIdentity = '';

  String _forcedIdentity = '';

  String _unansweredIdentity = '';
  int _unanswered = 0;
  DateTime _askAgainAfter = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isTesting => _testing;

  bool get checkedThisRun => _checkedThisRun && probe.supportFor(getBackendIdentity()) != ToolCallSupport.untested;

  ToolCallSupport get current => probe.supportFor(getBackendIdentity());

  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
  }

  static const _pingTools = [
    {
      'type': 'function',
      'function': {
        'name': 'report_ping',
        'description': 'Report that you received this request.',
        'parameters': {
          'type': 'object',
          'properties': {
            'ok': {'type': 'boolean', 'description': 'Always true.'},
          },
          'required': ['ok'],
        },
      },
    },
  ];

  static const _pingPrompt =
      'Call the report_ping tool with ok set to true. Respond ONLY with the '
      'tool call — no other text.';

  bool _canAsk({bool force = false}) =>
      !_testing &&
      !isBusy() &&
      isBackendReady() &&
      (force || (modelKnown() && (workerLaneReadyForPing == null || workerLaneReadyForPing!())));

  Future<void> test({bool force = false}) async {
    if (!_canAsk(force: force)) return;
    final identity = getBackendIdentity();
    if (force) {
      _unansweredIdentity = '';
      _forcedIdentity = identity;
      onForcedRetest?.call();
      probe.reset(identity);
    }
    if (probe.supportFor(identity) != ToolCallSupport.untested) return;
    await _ask(identity);
  }

  Future<void> _ask(String identity) async {
    _testing = true;
    onNotify();
    var settled = false;
    try {
      final resp = await invokeToolEval(
        fireToolEval,
        const ToolEvalSpec(
          prompt: _pingPrompt,
          tools: _pingTools,
          toolChoice: 'report_ping',
          maxLength: kPingToolMaxTokens,
          repeatPenalty: kScalarToolRepeatPenalty,
        ),
      );
      if (getBackendIdentity() == identity) {
        _checkedThisRun = true;
        if (resp != null && resp.calls.isNotEmpty) {
          probe.markSupported(identity);
          settled = true;
        } else if (resp != null && resp.text.trim().isNotEmpty) {
          probe.markXmlOnly(identity);
          settled = true;
        } else {
          _checkedThisRun = false;
        }
      }
    } catch (e) {
      debugPrint('[ToolSupport] Probe failed: $e');
      if (getBackendIdentity() == identity && !isToolTransportFailure(e)) {
        _checkedThisRun = true;
        probe.markXmlOnly(identity);
        settled = true;
      }
    } finally {
      _testing = false;
      if (!settled) _leftUntested(identity);
      if (!_disposed) onNotify();
      if (getBackendIdentity() != identity) Timer.run(onBackendMaybeChanged);
    }
  }

  void _leftUntested(String identity) {
    if (_lastAutoTestedIdentity == identity) _lastAutoTestedIdentity = '';
    if (getBackendIdentity() != identity) return;
    if (_unansweredIdentity != identity) {
      _unansweredIdentity = identity;
      _unanswered = 0;
    }
    _unanswered++;
    if (_unanswered <= retryGaps.length) {
      final gap = retryGaps[_unanswered - 1];
      _askAgainAfter = now().add(gap);
      if (gap > Duration.zero && !_disposed) {
        _retryTimer?.cancel();
        _retryTimer = Timer(gap, onBackendMaybeChanged);
      }
    }
  }

  bool _mayAsk(String identity) {
    if (identity != _unansweredIdentity) return true;
    if (_unanswered > retryGaps.length) return false;
    return !now().isBefore(_askAgainAfter);
  }

  void onBackendMaybeChanged() {
    if (_disposed) return;
    final identity = getBackendIdentity();
    if (identity != _forcedIdentity) _forcedIdentity = '';
    if (identity == _lastAutoTestedIdentity) return;
    if (_testing) return;
    if (!isBackendReady() || isBusy() || !modelKnown()) return;
    if (workerLaneReadyForPing != null && !workerLaneReadyForPing!()) return;
    if (probe.supportFor(identity) != ToolCallSupport.untested) {
      _lastAutoTestedIdentity = identity;
      return;
    }
    if (!_mayAsk(identity)) return;
    _lastAutoTestedIdentity = identity;
    _seedOrTest(identity);
  }

  Future<void> _seedOrTest(String identity) async {
    final fetch = _forcedIdentity == identity ? null : fetchMetadataToolVerdict;
    if (fetch != null) {
      bool? verdict;
      try {
        verdict = await fetch();
      } catch (e) {
        debugPrint('[ToolSupport] metadata fetch failed: $e');
        verdict = null;
      }
      if (getBackendIdentity() != identity) {
        if (_lastAutoTestedIdentity == identity) _lastAutoTestedIdentity = '';
        Timer.run(onBackendMaybeChanged);
        return;
      }
      if (verdict != null &&
          !_testing &&
          _forcedIdentity != identity &&
          probe.supportFor(identity) == ToolCallSupport.untested) {
        verdict ? probe.markSupported(identity) : probe.markXmlOnly(identity);
        return;
      }
      if (verdict != null) return;
    }
    if (!_canAsk()) {
      if (_lastAutoTestedIdentity == identity) _lastAutoTestedIdentity = '';
      return;
    }
    if (probe.supportFor(identity) != ToolCallSupport.untested) return;
    await _ask(identity);
  }
}
