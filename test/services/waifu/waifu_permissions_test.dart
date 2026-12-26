// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  group('isSafeWaifuCommand', () {
    test('allows read-only test and inspection commands', () {
      for (final cmd in [
        'dart test',
        'dart test 2>&1',
        'dart analyze',
        'flutter test --reporter compact',
        'ls -R lib test',
        'cat lib/src/points.dart',
        'tail -20',
        'grep -rn splitPoints lib',
        'git status',
        'git diff --stat',
        'git log --oneline -5',
        'sed -n 1,20p pubspec.yaml',
        'dart test 2>&1 | tail -20',
        'ls; pwd',
        'dart test && dart analyze',
        'find lib -name "*.dart"',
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
          patterns: ['dart test 2>&1', 'tail -20'],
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
      expect(map['read'], 'allow');
      expect(map['glob'], 'allow');
      expect(map['grep'], 'allow');
      expect(map['list'], 'allow');
      expect(map['edit'], 'ask');
      expect((map['bash'] as Map)['*'], 'ask');
      expect(map['external_directory'], 'deny');
      final plan = openCodePlanPermissionMap(folderJail: true);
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
      final client = OpenCodeClient(
        baseUri: Uri.parse('http://127.0.0.1:65500'),
        clientFactory: () => MockClient((request) async {
          replies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('true', 200);
        }),
      );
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

    Future<void> ask(String permission, List<String> patterns) async {
      harness.onPermissionAsk(
        OpenCodePermissionAsked(
          permissionId: 'per_$permission',
          sessionId: 'ses_1',
          permission: permission,
          patterns: patterns,
        ),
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
        await ask('bash', ['dart test 2>&1', 'tail -20']);
        expect(asked, isEmpty);
        expect(replies.single, {'reply': 'once'});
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
    WaifuHarness harnessFor(MockClient handler, WaifuSession session) =>
        WaifuHarness(
          session: session,
          client: OpenCodeClient(
            baseUri: Uri.parse('http://127.0.0.1:65502'),
            clientFactory: () => handler,
          ),
          sessionId: 'ses_1',
          onAsk: (req) async => WaifuAskDecision.allowOnce,
        );

    MockClient recording(List<Map<String, dynamic>> replies, int status) =>
        MockClient((request) async {
          replies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('{"error":"not found"}', status);
        });

    test(
      'a 404 on a permission reply neither snags nor aborts the turn',
      () async {
        final session = WaifuSession(
          folderRoot: '/tmp/project',
          coworker: CharacterCard(name: 'Vera'),
        );
        final replies = <Map<String, dynamic>>[];
        final harness = harnessFor(recording(replies, 404), session);
        harness.onPermissionAsk(
          OpenCodePermissionAsked(
            permissionId: 'per_stale',
            sessionId: 'ses_1',
            permission: 'edit',
            patterns: ['lib/a.dart'],
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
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
      final harness = harnessFor(recording(replies, 200), session);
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
      final harness = harnessFor(recording(replies, 200), session);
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
