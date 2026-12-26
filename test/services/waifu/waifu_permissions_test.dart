// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

// Exercise the event sink and record its decisions without an HTTP server.
class _Decisions extends Fake implements OpenCodeClient {
  _Decisions(this.replies, {this.expired = false});
  final List<Map<String, dynamic>> replies;
  final bool expired;

  @override
  Future<void> respondPermission({
    required String sessionId,
    required String permissionId,
    required String response,
  }) async {
    replies.add({'reply': response});
    if (expired) throw StateError('OpenCode action failed: 404');
  }

  @override
  Future<void> abort(String sessionId) async {
    replies.add({'abort': sessionId});
  }
}

void main() {
  group('isSafeWaifuCommand', () {
    test('allows read-only inspection commands', () {
      for (final cmd in [
        'ls -R lib test',
        'cat lib/src/points.dart',
        'tail -20',
        'grep -rn splitPoints lib',
        'find lib -name "*.dart"',
        'rg -n "class Studio" lib',
        "grep -r 'test case' lib",
        'git status',
        'git diff --stat',
        'git log --oneline -5',
        'sed -n 1,20p pubspec.yaml',
        'ls; pwd',
        'wc -l lib/src/*.dart',
        'echo done 2>/dev/null',
      ]) {
        expect(isSafeWaifuCommand(cmd), isTrue, reason: cmd);
      }
      // Chaining read-only segments stays safe; the chain hides nothing.
      for (final cmd in [
        'git status && git diff --stat',
        'ls test | wc -l',
        'grep -rn splitPoints lib 2>/dev/null | head -5',
      ]) {
        expect(isSafeWaifuCommand(cmd), isTrue, reason: cmd);
      }
    });

    test('asks about commands that write, run or hide work', () {
      for (final cmd in [
        'dart test',
        'dart test 2>&1',
        'dart analyze',
        'flutter test --reporter compact',
        'dart test 2>&1 | tail -20',
        'dart test && dart analyze',
        'git diff --output=patch.txt',
        'ls & echo hi',
        'rg --pre formatter word',
        'rg --pre "formatter" word',
        'rg "search" lib && npm install',
        r'grep "input $(pwd)" lib',
        'sed -n 1w out',
        'git diff > patch',
        'cat ../other',
        'cat /etc/passwd',
        'dart format lib',
        'dart test --update-goldens',
        'git commit -m fix',
        'git push',
        'git reset --hard',
        'git branch new-feature',
        'rm -rf build',
        'mv a.dart b.dart',
        'cp a.dart b.dart',
        'find . -name "*.tmp" -delete',
        r'find . -exec rm {} \;',
        'sed -i s/a/b/ file.txt',
        'sed -n 1p -i',
        'find -delete',
        'tail -f serve.log',
        'echo hi > out.txt',
        'dart test > log.txt',
        r'ls $(pwd)',
        'echo `date`',
        'FOO=1 dart test',
        'sort -o sorted.txt in.txt',
        'uniq in.txt out.txt',
        'sed -n 1p a.txt | tee b.txt',
        'dart run bin/main.dart',
      ]) {
        expect(isSafeWaifuCommand(cmd), isFalse, reason: cmd);
      }
      // A chain inherits its worst segment, and nothing is a write candidate.
      expect(isSafeWaifuCommand(''), isFalse, reason: 'empty is not a read');
      expect(
        isSafeWaifuCommand('dart test && git push'),
        isFalse,
        reason: 'the read does not vouch for the push behind it',
      );
    });
  });

  group('classifyWaifuPermission', () {
    test('reads and planning are quiet inside the folder jail', () {
      expect(
        classifyWaifuPermission(
          permission: 'read',
          patterns: ['lib/src/points.dart'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
      );
      expect(
        classifyWaifuPermission(
          permission: 'grep',
          patterns: ['TODO'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
      );
      expect(
        classifyWaifuPermission(
          permission: 'list',
          patterns: ['lib'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
      );
      expect(
        classifyWaifuPermission(
          permission: 'todowrite',
          patterns: const [],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
      );
    });

    test('a read pattern escaping the folder asks', () {
      expect(
        classifyWaifuPermission(
          permission: 'read',
          patterns: ['../secrets.env'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.ask,
      );
      // With the jail off, the same read is unremarkable.
      expect(
        classifyWaifuPermission(
          permission: 'read',
          patterns: ['../secrets.env'],
          folderJail: false,
        ),
        WaifuPermissionVerdict.allow,
      );
    });

    test('edits always ask', () {
      expect(
        classifyWaifuPermission(
          permission: 'edit',
          patterns: ['lib/src/points.dart'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.ask,
      );
      expect(
        classifyWaifuPermission(
          permission: 'write',
          patterns: const [],
          folderJail: false,
        ),
        WaifuPermissionVerdict.ask,
        reason: 'no jail and no patterns still cannot skip the ask',
      );
    });

    test('safe bash commands pass and unsafe ones ask', () {
      expect(
        classifyWaifuPermission(
          permission: 'bash',
          patterns: ['git status', 'tail -20'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
      );
      expect(
        classifyWaifuPermission(
          permission: 'bash',
          patterns: ['dart test', 'rm -rf build'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.ask,
      );
      expect(
        classifyWaifuPermission(
          permission: 'bash',
          patterns: const [],
          folderJail: true,
        ),
        WaifuPermissionVerdict.ask,
      );
    });

    test('leaving a jailed folder is refused; outside a jail it asks', () {
      expect(
        classifyWaifuPermission(
          permission: 'external_directory',
          patterns: ['/etc'],
          folderJail: true,
        ),
        WaifuPermissionVerdict.deny,
      );
      expect(
        classifyWaifuPermission(
          permission: 'external_directory',
          patterns: ['/etc'],
          folderJail: false,
        ),
        WaifuPermissionVerdict.ask,
      );
    });

    test('unknown permissions ask', () {
      expect(
        classifyWaifuPermission(
          permission: 'webfetch',
          patterns: const [],
          folderJail: true,
        ),
        WaifuPermissionVerdict.ask,
      );
      expect(
        classifyWaifuPermission(
          permission: 'todowrite',
          patterns: const [],
          folderJail: true,
        ),
        WaifuPermissionVerdict.allow,
        reason:
            'todowrite is on the quiet list, so the ask is the default only',
      );
    });
  });

  group('permission map', () {
    test('reads never ask; edits and bash still do', () {
      final map = openCodePermissionMap(folderJail: true, yolo: false);
      expect(map['*'], 'ask');
      expect(map['read'], 'allow');
      expect(map['glob'], 'allow');
      expect(map['grep'], 'allow');
      expect(map['list'], 'allow');
      expect(map['edit'], 'ask');
      expect((map['bash'] as Map)['*'], 'ask');
      expect(map['external_directory'], 'deny');
      final plan = openCodePlanPermissionMap(folderJail: true);
      expect(plan['*'], 'deny');
      expect(plan['read'], 'allow');
      expect(plan['edit'], 'deny');
    });
  });

  group('harness permission replies', () {
    late List<Map<String, dynamic>> replies;
    late List<WaifuAskRequest> asked;
    late WaifuHarness harness;

    setUp(() {
      replies = [];
      asked = [];
      final session = WaifuSession(
        folderRoot: '/tmp/project',
        coworker: CharacterCard(name: 'Vera'),
      );
      final client = _Decisions(replies);
      harness = WaifuHarness(
        session: session,
        client: client,
        sessionId: 'ses_1',
        onAsk: (req) async {
          asked.add(req);
          return WaifuAskDecision.allowOnce;
        },
      );
    });

    var serial = 0;
    Future<void> ask(
      String permission,
      List<String> patterns, {
      String? raw,
      String? cwd,
      bool missing = false,
    }) async {
      replies.clear();
      final call = 'call_${serial++}';
      if (permission == 'bash' && !missing) {
        harness.onToolInput(
          OpenCodeToolEvent(
            sessionId: 'ses_1',
            name: 'bash',
            callId: call,
            detail: '',
            ok: false,
            pending: true,
            input: {'command': raw ?? patterns.join(' | '), 'workdir': ?cwd},
          ),
        );
      }
      dispatchOpenCodeEvent(
        openCodeEventFromJson({
          'type': 'permission.asked',
          'properties': {
            'id': 'per_$call',
            'sessionID': 'ses_1',
            'permission': permission,
            'patterns': patterns,
            'tool': {'callID': call},
          },
        })!,
        harness,
      );
      for (var i = 0; i < 100 && replies.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test(
      'a read and a safe command are answered without asking the user',
      () async {
        await ask('read', ['lib/src/points.dart']);
        expect(asked, isEmpty);
        expect(replies.single, {'reply': 'once'});

        replies.clear();
        await ask('bash', ['git status', 'tail -20']);
        expect(asked, isEmpty);
        expect(replies.single, {'reply': 'once'});
      },
    );

    test('a job grant covers only the selected project operation, never a whole shell', () async {
      harness.onAsk = (request) async {
        asked.add(request);
        return WaifuAskDecision.remember;
      };
      await ask('bash', ['flutter test']);
      expect(asked.single.grant, (label: 'flutter test', project: true));
      expect(replies.single, {'reply': 'once'});
      await ask('bash', ['flutter test test/a.dart', 'tail -20']);
      expect(asked, hasLength(1));
      expect(replies.single, {'reply': 'once'});
      await ask('bash', ['flutter test'], raw: 'flutter test > log');
      await ask('bash', ['flutter test', 'git push']);
      await ask('bash', ['flutter test'], cwd: 'other');
      await ask('bash', ['flutter test'], missing: true);
      await ask('bash', ['flutter test --update-goldens']);
      await ask('bash', ['npm install']);
      expect(asked.skip(1).map((r) => r.grant), everyElement(isNull));
      expect(asked, hasLength(7));
      await ask('bash', ['flutter build linux']);
      expect(asked.last.grant, (label: 'flutter build linux', project: true));
      harness.session.approvals.revoke(asked.first.grant!);
      await ask('bash', ['flutter test']);
      expect(asked, hasLength(9));
      harness.session.pathMode = WaifuPathMode.wholeDisk;
      await ask('bash', ['flutter test']);
      expect(asked, hasLength(10));
      expect(asked.last.grant, isNull);
    });

    test(
      'session file approvals are exact and never saved with project jobs',
      () async {
        final root = await Directory.systemTemp.createTemp('waifu-approvals');
        addTearDown(() => root.delete(recursive: true));
        final store = WaifuStore(root.path);
        harness.onAsk = (request) async {
          asked.add(request);
          return WaifuAskDecision.remember;
        };
        await ask('edit', ['lib/a.dart']);
        await ask('edit', ['lib/a.dart']);
        await ask('edit', ['lib/b.dart']);
        expect(asked, hasLength(2));
        await ask('edit', ['../other']);
        expect(asked.last.grant, isNull);
        await ask('bash', ['dart analyze']);
        final s = WaifuSession(
          folderRoot: root.path,
          coworker: CharacterCard(name: 'Vera'),
        );
        for (final g in harness.session.approvals.allowed) {
          s.approvals.remember(g);
        }
        await store.saveLast(s);
        final loaded = (await store.loadSession(root.path))!;
        expect(loaded.approvals.allowed.single, (
          label: 'dart analyze',
          project: true,
        ));
        expect(loaded.approvals.recent, isEmpty);
        expect(await store.loadSession('${root.path}-other'), isNull);
        loaded.approvals.revoke(loaded.approvals.allowed.single);
        await store.saveLast(loaded);
        expect((await store.loadLast())!.approvals.allowed, isEmpty);
      },
    );

    test(
      'Plan refuses shell work and Yolo respects the folder boundary',
      () async {
        harness.session.mode = WaifuMode.plan;
        await ask('bash', ['git status']);
        expect(replies.single['reply'], 'reject');
        harness.session.mode = WaifuMode.yolo;
        await ask('external_directory', ['../outside']);
        expect(replies.single['reply'], 'reject');
        await ask('edit', ['lib/a.dart']);
        expect(replies.single['reply'], 'once');
        expect(asked, isEmpty);
      },
    );

    test(
      'simultaneous requests share one prompt only for the same file',
      () async {
        final answer = Completer<WaifuAskDecision>();
        harness.onAsk = (req) {
          asked.add(req);
          return answer.future;
        };
        for (final id in ['per_a', 'per_b']) {
          harness.onPermissionAsk(
            OpenCodePermissionAsked(
              permissionId: id,
              sessionId: 'ses_1',
              permission: 'edit',
              patterns: ['lib/a.dart'],
            ),
          );
        }
        await Future<void>.delayed(Duration.zero);
        expect(asked, hasLength(1));
        answer.complete(WaifuAskDecision.remember);
        await Future<void>.delayed(Duration.zero);
        expect(replies.map((e) => e['reply']), ['once', 'once']);
        expect(asked, hasLength(1));
        harness.session.approvals.endSession();
        expect(harness.session.approvals.allowed, isEmpty);
      },
    );
    test('an edit asks and honors the answer', () async {
      await ask('edit', ['lib/src/points.dart']);
      expect(asked, hasLength(1));
      expect(asked.single.toolName, 'edit');
      expect(replies.single, {'reply': 'once'});
    });

    test('a jailed external directory is refused without asking', () async {
      await ask('external_directory', ['/etc/passwd']);
      expect(asked, isEmpty);
      expect(replies.single, {'reply': 'reject'});
    });
  });

  group('stale decision delivery', () {
    WaifuHarness harnessFor(OpenCodeClient client, WaifuSession session) =>
        WaifuHarness(
          session: session,
          client: client,
          sessionId: 'ses_1',
          onAsk: (req) async => WaifuAskDecision.allowOnce,
        );

    test(
      'a 404 on a permission reply neither snags nor aborts the turn',
      () async {
        final session = WaifuSession(
          folderRoot: '/tmp/project',
          coworker: CharacterCard(name: 'Vera'),
        );
        final replies = <Map<String, dynamic>>[];
        final harness = harnessFor(_Decisions(replies, expired: true), session);
        harness.onAsk = (_) async => WaifuAskDecision.remember;
        harness.onPermissionAsk(
          OpenCodePermissionAsked(
            permissionId: 'per_stale',
            sessionId: 'ses_1',
            permission: 'edit',
            patterns: ['lib/a.dart'],
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(session.approvals.allowed, isEmpty);
        // Without stale tolerance the guard aborts, and the abort post is a
        // second request that also 404s.
        expect(
          replies,
          hasLength(1),
          reason: 'the reply is posted once and a 404 does not stack a retry',
        );
        expect(
          session.transcript.where(
            (m) => m.kind == WaifuMsgKind.stage && m.text.contains('snag'),
          ),
          isEmpty,
        );
      },
    );

    test('a duplicate permission event is answered once', () async {
      final replies = <Map<String, dynamic>>[];
      final session = WaifuSession(
        folderRoot: '/tmp/project',
        coworker: CharacterCard(name: 'Vera'),
      );
      final harness = harnessFor(_Decisions(replies), session);
      final ask = OpenCodePermissionAsked(
        permissionId: 'per_dup',
        sessionId: 'ses_1',
        permission: 'read',
        patterns: ['lib/a.dart'],
      );
      harness.onPermissionAsk(ask);
      harness.onPermissionAsk(ask);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(replies, hasLength(1));
      expect(
        replies.single['reply'],
        'once',
        reason: 'a quiet read is auto-allowed, not left hanging',
      );
    });

    test('an ask from another sitting is ignored', () async {
      final replies = <Map<String, dynamic>>[];
      final session = WaifuSession(
        folderRoot: '/tmp/project',
        coworker: CharacterCard(name: 'Vera'),
      );
      final harness = harnessFor(_Decisions(replies), session);
      harness.onPermissionAsk(
        OpenCodePermissionAsked(
          permissionId: 'per_other',
          sessionId: 'ses_OLD',
          permission: 'read',
          patterns: ['lib/a.dart'],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(replies, isEmpty);
      expect(
        session.transcript,
        isEmpty,
        reason: 'a stale sitting leaves nothing in the board either',
      );
    });
  });
}
