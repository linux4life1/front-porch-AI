// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';

import 'waifu.dart';

/// Synthetic cards must never resolve a namesake in the user's library.
class PracticeCoworker extends CharacterCard {
  PracticeCoworker(String name, String personality) : super(name: name, personality: personality, dbId: 'practice-$name');
}

/// A local event source for the regular harness. No server, HTTP fallback,
/// language runtime, file writes or model provider is available here.
class WaifuPracticeClient extends OpenCodeClient {
  WaifuPracticeClient(this.session)
    : super(
        baseUri: Uri(scheme: 'practice', path: 'clock'),
        clientFactory: () => throw StateError('Offline practice'),
      );

  final WaifuSession session;
  static const folder = 'clock-workshop';
  static const title = 'Hide empty minutes';
  static const file = 'duration.py';
  static const command = 'pytest test_duration.py';
  static const before = 'parts.append(f"{minutes}m")';
  static const after = 'if minutes:\n    parts.append(f"{minutes}m")';
  static const patch = '@@ -1 +1,2 @@\n-$before\n+if minutes:\n+    $before';
  static List<CharacterCard> library() => [
    PracticeCoworker('Clover', 'I like small repairs and clear tests.'),
    PracticeCoworker('Luna', 'I check edge cases and review changes.'),
  ];

  static Future<WaifuFolderListing> list(String path) async => WaifuFolderListing(
    path: path,
    parentPath: path == folder ? 'Workshop' : null,
    directories: path == folder ? const [] : const [WaifuDirEntry(name: folder, path: folder)],
    projectHints: path == folder ? const ['.git'] : const [],
  );

  int get checkpoint {
    final progress = tested
        ? (session.roster.length > 1 ? 4 : 3)
        : session.tasks.isNotEmpty
        ? 2
        : inspected
        ? 1
        : 0;
    return (session.member(0).name == 'Luna' ? 110 : 100) + progress;
  }

  bool inspected = false;
  bool edited = false;
  bool tested = false;
  bool triedUndo = false;
  bool _summary = false;
  int _turn = 0;
  bool _stopped = false;
  final _requests = <String, Completer<bool>>{};
  ({bool edited, bool tested}) _previous = (edited: false, tested: false);
  ({bool edited, bool tested})? _redo;

  @override
  Future<void> respondPermission({required String sessionId, required String permissionId, required String response}) async {
    _requests.remove(permissionId)?.complete(response == 'once');
  }

  @override
  Future<void> abort(String sessionId) async {
    _stopped = true;
    for (final request in _requests.values) {
      request.complete(false);
    }
    _requests.clear();
  }

  @override
  Future<void> revert({required String sessionId, required String messageId}) async {
    _redo = (edited: edited, tested: tested);
    edited = _previous.edited;
    tested = _previous.tested;
    triedUndo = true;
  }

  @override
  Future<void> unrevert(String sessionId) async {
    if (_redo case final saved?) {
      edited = saved.edited;
      tested = saved.tested;
      _redo = null;
    }
  }

  @override
  Future<void> summarize(String sessionId, {required String providerId, required String modelId}) async {
    _summary = true;
  }

  @override
  Future<Map<String, dynamic>?> latestAssistant(String sessionId) async => {'id': 'turn-$_turn', 'summary': _summary};

  @override
  Future<void> promptAndPump({
    required String sessionId,
    required List<Map<String, dynamic>> parts,
    required OpenCodeEventSink sink,
    String? agent,
    String? system,
    String? providerID,
    String? modelID,
  }) async {
    session.openCodeSessionId = sessionId;
    _stopped = false;
    _summary = false;
    _previous = (edited: edited, tested: tested);
    _redo = null;
    final id = 'turn-${++_turn}';
    final text = session.transcript.last.text;
    final review = session.reviewTaskFor(text);
    final task = session.taskFor(text);

    Future<bool> tool(String name, String detail) async {
      final call = '$id-$name';
      void emit({required bool pending, required bool ok}) {
        dispatchOpenCodeEvent(
          OpenCodeToolEvent(
            name: name,
            detail: detail,
            sessionId: sessionId,
            callId: call,
            messageId: id,
            pending: pending,
            ok: ok,
            input: switch (name) {
              'bash' => const {'command': command},
              'edit' => const {'filePath': file, 'oldString': before, 'newString': after},
              _ => const {'filePath': file},
            },
            metadata: name == 'edit' ? const {'diff': patch} : const {},
          ),
          sink,
        );
      }

      emit(pending: true, ok: false);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (_stopped) return false;
      var allowed = true;
      if (name != 'read') {
        final answer = _requests[call] = Completer<bool>();
        sink.onPermissionAsk(OpenCodePermissionAsked(sessionId: sessionId, permissionId: call, permission: name, patterns: [detail], callId: call));
        allowed = await answer.future;
      }
      if (!_stopped) emit(pending: false, ok: allowed);
      return allowed && !_stopped;
    }

    void reply(String line) {
      if (_stopped) return;
      sink.onTextDelta(line, messageId: id);
      sink.onIdle();
    }

    if (!await tool('read', file)) return;
    inspected = true;
    if (review != null) {
      reply(
        edited ? 'The guard skips zero minutes. 3,601 seconds gives 1h 1s and 3,661 gives 1h 1m 1s.' : 'The formatter still prints zero minutes.',
      );
      return;
    }
    if (agent == 'plan' || task == null && !edited && !RegExp(r'\b(fix|hide|omit|skip|edit)\b', caseSensitive: false).hasMatch(text)) {
      reply(
        edited
            ? 'The formatter now skips zero minutes.'
            : 'duration.py always adds the minutes. We can check for a nonzero value before appending them.',
      );
      return;
    }
    if (!edited) {
      if (!await tool('edit', file)) {
        reply('The edit was denied. The formatter is unchanged.');
        return;
      }
      edited = true;
    }
    if (!tested) {
      if (!await tool('bash', command)) {
        reply('The edit is in place. The test command was denied, so the two examples are still unchecked.');
        return;
      }
      tested = true;
    }
    reply('The clock skips empty minutes. Both examples passed the simulated tests.');
  }
}
