// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/services.dart';

import 'waifu_opencode_seat.dart';
import 'waifu_session.dart';
import 'waifu_store.dart';
import 'waifu_permissions.dart';
import 'waifu_question.dart';
import 'waifu_jail.dart';
import 'waifu_sit_down.dart';

class WaifuInteractions {
  WaifuInteractions(this.seat, this.store, this.cancelled, this.fail);
  final WaifuOpenCodeSeat seat;
  WaifuSession get session => seat.session;
  final WaifuStore? store;
  final bool Function() cancelled;
  final void Function(String) fail;
  bool get _aborted => cancelled();
  final _questions = <String>{};
  int _turn = 0;
  final _commands = <String, Map<String, dynamic>>{};
  final _permissionReplies = <String>{};

  void reset() {
    _pending = Future.value();
    _questions.clear();
    _turn++;
    _commands.clear();
    _permissionReplies.clear();
  }

  void track(OpenCodeToolEvent event) {
    if (event.name == 'bash' && event.callId.isNotEmpty && event.sessionId == seat.sessionId && event.input.containsKey('command')) {
      _commands[event.callId] = event.input;
    }
  }

  // OpenCode can request several actions at once. Resolve in order so a
  // second matching request sees the first grant and dialogs never stack.
  Future<void> _pending = Future.value();
  void ask(OpenCodePermissionAsked ask, WaifuAskFn? onAsk) {
    final turn = _turn;
    final client = seat.client;
    final mode = session.mode;
    final pathMode = session.pathMode;
    _pending = _pending.then((_) async {
      if (turn != _turn || client != seat.client || _aborted) return;
      await _guardInteraction(_replyPermission(ask, onAsk, mode, pathMode));
    });
  }

  void question(OpenCodeQuestionAsked event, WaifuQuestionFn? onQuestion) {
    if (!_questions.add(event.id)) return;
    unawaited(_guardInteraction(_answer(event, onQuestion)));
  }

  Future<void> _guardInteraction(Future<void> action) async {
    try {
      await action;
    } catch (e) {
      if (!_aborted) {
        fail('Could not deliver your decision to OpenCode: $e');
      }
    }
  }

  Future<void> _answer(OpenCodeQuestionAsked event, WaifuQuestionFn? onQuestion) async {
    final client = seat.client;
    if (client == null || event.sessionId != seat.sessionId) return;
    final answers = <List<String>>[];
    for (final question in event.questions) {
      final request = WaifuQuestionRequest.fromOpenCode(question);
      final answer = await onQuestion?.call(request) ?? const <String>[];
      if (_aborted || event.sessionId != seat.sessionId) return;
      if (answer.isEmpty) break;
      answers.add(answer);
    }
    final complete = answers.isNotEmpty && answers.length == event.questions.length;
    await _deliverStaleTolerant(client.answerQuestion(event.id, complete ? answers : null));
  }

  /// A decision delivery can race the server that issued the ask: a re-sit,
  /// a duplicate event or an already-answered request makes OpenCode reply 404.
  /// That is not a safety failure and must not abort the turn — the stream
  /// close surfaces a genuinely dead seat on its own.
  Future<bool> _deliverStaleTolerant(Future<void> delivery) async {
    try {
      await delivery;
      return true;
    } on StateError catch (e) {
      if (!e.message.contains('404')) rethrow;
      debugPrint('[waifu] decision already resolved server-side: $e');
      return false;
    }
  }

  Future<void> _replyPermission(OpenCodePermissionAsked ask, WaifuAskFn? onAsk, WaifuMode mode, WaifuPathMode pathMode) async {
    final client = seat.client;
    final id = seat.sessionId;
    if (_aborted || client == null || id == null || ask.sessionId != id || !_permissionReplies.add(ask.permissionId)) return;
    final jailed = pathMode == WaifuPathMode.folderJail;
    final approvals = session.approvals;
    final turn = _turn;
    bool stale() =>
        _aborted ||
        turn != _turn ||
        id != seat.sessionId ||
        client != seat.client ||
        mode != session.mode ||
        jailed != (session.pathMode == WaifuPathMode.folderJail);
    final tool = ask.permission;
    final input = tool == 'bash' ? _commands[ask.callId] : null;
    // OpenCode may split or simplify permission patterns. Always inspect the
    // actual tool input too, and never remember an unverified working folder.
    final command = input?['command'];
    final workdir = input?['workdir'];
    final verified =
        tool != 'bash' ||
        (command is String && command.isNotEmpty && ask.patterns.isNotEmpty && (workdir == null || workdir == '.' || workdir == session.folderRoot));
    final patterns = <String>{if (tool == 'bash' && command is String) command, ...ask.patterns}.toList();
    var verdict = classifyWaifuPermission(permission: tool, patterns: patterns, folderJail: jailed);
    if (verdict != WaifuPermissionVerdict.deny) {
      if (mode == WaifuMode.yolo) {
        verdict = WaifuPermissionVerdict.allow;
      } else if (mode == WaifuMode.plan && !kWaifuQuietPermissions.contains(tool) && tool != 'external_directory') {
        verdict = WaifuPermissionVerdict.deny;
      } else if (!verified) {
        verdict = WaifuPermissionVerdict.ask;
      }
    }
    final grant = verified && jailed && mode == WaifuMode.build && verdict == WaifuPermissionVerdict.ask ? waifuGrantFor(tool, patterns) : null;
    final remembered = grant != null && approvals.has(grant);
    var decision = verdict == WaifuPermissionVerdict.deny ? WaifuAskDecision.deny : WaifuAskDecision.allowOnce;
    final prompt = verdict == WaifuPermissionVerdict.ask && !remembered;
    if (prompt && !stale()) {
      decision =
          await onAsk?.call(
            WaifuAskRequest(
              toolName: tool,
              grant: grant,
              summary: [if (tool == 'bash' && workdir != null) 'Working folder: $workdir', ...patterns].join('\n'),
              why: switch (grant?.project) {
                true =>
                  'This can run project code and change files. Remembering allows ${grant!.label} for all teammates in ${session.folderRoot}, including after reopening. Revoke with /approvals.',
                false => 'Remembering allows this team to edit only this file until you leave the workspace. Revoke with /approvals.',
                null => switch (tool) {
                  'bash' =>
                    verified
                        ? 'This command may change files, run code or contact a service. Review it before allowing it once.'
                        : 'The full command or its working folder could not be verified. Only a one-time approval is available.',
                  'external_directory' => 'This action reaches outside the selected project.',
                  _ => 'Review this request before allowing it once.',
                },
              },
            ),
          ) ??
          WaifuAskDecision.deny;
    }
    if (_aborted || turn != _turn || client != seat.client || id != seat.sessionId) return;
    final denied = stale() || decision == WaifuAskDecision.deny;
    // Never delegate a wildcard grant to the server. Commit only after a
    // successful reply, so an expired prompt cannot create new trust.
    final delivered = await _deliverStaleTolerant(
      client.respondPermission(sessionId: id, permissionId: ask.permissionId, response: denied ? 'reject' : 'once'),
    );
    if (!delivered || stale()) return;
    if (decision == WaifuAskDecision.remember && grant != null) approvals.remember(grant);
    final reason = denied
        ? 'Denied'
        : remembered
        ? 'Remembered'
        : prompt
        ? 'Approved'
        : 'Automatic';
    approvals.record('$reason · ${grant?.label ?? (tool == "bash" ? patterns.join(" · ") : tool)}');
    if (decision == WaifuAskDecision.remember && grant?.project == true) {
      await store?.saveLast(session);
    }
  }
}
