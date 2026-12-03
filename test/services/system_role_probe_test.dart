// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Guards for the --jinja system-message drop (SystemRoleProbe).
//
// The defect, reproduced on the maintainer's own machine with KoboldCpp
// 1.117.1 and the app's own launch flags: a GGUF whose embedded chat template
// has no branch for the system role (intervitens-mini-magnum-12b-v1.1 ends its
// role loop with raise_exception('Only user and assistant roles are
// supported!')) makes KoboldCpp discard the ENTIRE leading system message —
// HTTP 200, plausible reply, no warning. A 266-token system block arrived as 0
// tokens. Front Porch AI puts the character card, persona, scenario and
// examples in that message, so those users were chatting with no character at
// all.
//
// The loopback server below is a KoboldCpp stand-in with a switchable
// template. It does NOT only subtract the system message — that was the gap
// that let a false-positive ship. It can also ADD a default preamble when no
// system message is supplied, truncate rather than drop, pad every request,
// and report constant usage numbers. Those are the four ways a server can
// fool a naive present-vs-absent A/B, and every one of them is measured
// against the real decision rule here.
//
// Ground truth for the bands, measured live against KoboldCpp 1.117.1:
//   gemma-4-31B                          delivered 211/212 = 0.995 -> honored
//   gemma-4-31B + 120-token preamble     delivered 211/212 = 0.995 -> honored
//   mini-magnum-12b-v1.1                 delivered   0/222 = 0.000 -> dropped
//   mini-magnum + preamble               delivered   0/222 = 0.000 -> dropped

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/openai_chat_stream.dart';
import 'package:front_porch_ai/services/system_role_probe.dart';

enum FakeTemplate { honorsSystem, dropsSystem, defaultPreambleWhenNoSystem, dropsSystemAlwaysPreamble, truncatesSystem }

enum FakeFault { none, serverError, noUsage, constantUsage }

const int kFakePreambleWords = 120;

void main() {
  late HttpServer server;
  late List<Map<String, dynamic>> received;
  late FakeTemplate template;
  late FakeFault fault;

  late int pad;

  late int truncateSystemAt;

  late int failFirstRequests;

  late Duration responseDelay;

  String baseUrl() => 'http://127.0.0.1:${server.port}';

  int wordsIn(Object? content) {
    if (content is String) {
      final trimmed = content.trim();
      if (trimmed.isEmpty) return 0;
      return trimmed.split(RegExp(r'\s+')).length;
    }
    if (content is List) {
      var n = 0;
      for (final part in content) {
        if (part is Map && part['type'] == 'text') n += wordsIn(part['text']);
      }
      return n;
    }
    return 0;
  }

  int systemCost(Object? content) => switch (template) {
    FakeTemplate.dropsSystem || FakeTemplate.dropsSystemAlwaysPreamble => 0,
    FakeTemplate.truncatesSystem => min(wordsIn(content), truncateSystemAt),
    FakeTemplate.honorsSystem || FakeTemplate.defaultPreambleWhenNoSystem => wordsIn(content),
  };

  setUp(() async {
    HttpOverrides.global = null;
    received = [];
    template = FakeTemplate.honorsSystem;
    fault = FakeFault.none;
    pad = 0;
    truncateSystemAt = 0;
    failFirstRequests = 0;
    responseDelay = Duration.zero;
    SystemRoleProbe.instance.resetForTest();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final body = await utf8.decoder.bind(req).join();
      final payload = jsonDecode(body) as Map<String, dynamic>;
      received.add(payload);
      if (responseDelay > Duration.zero) {
        await Future<void>.delayed(responseDelay);
      }
      try {
        if (fault == FakeFault.serverError || failFirstRequests-- > 0) {
          req.response.statusCode = 503;
          await req.response.close();
          return;
        }
        var prompt = 6 + pad; // per-request template overhead + padding
        var sawSystem = false;
        for (final m in (payload['messages'] as List).cast<Map>()) {
          if (m['role'] == 'system') {
            sawSystem = true;
            prompt += systemCost(m['content']);
          } else {
            prompt += wordsIn(m['content']);
          }
        }
        if (template == FakeTemplate.dropsSystemAlwaysPreamble ||
            (template == FakeTemplate.defaultPreambleWhenNoSystem && !sawSystem)) {
          prompt += kFakePreambleWords;
        }
        if (fault == FakeFault.constantUsage) prompt = 999;
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType('application', 'json');
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'ok'},
                'finish_reason': 'length',
              },
            ],
            if (fault != FakeFault.noUsage) 'usage': {'prompt_tokens': prompt, 'completion_tokens': 1},
          }),
        );
        await req.response.close();
      } catch (_) { /* no-op */ }
    });
  });

  tearDown(() async {
    SystemRoleProbe.instance.resetForTest();
    await server.close(force: true);
  });

  SystemRoleProbe newProbe() => SystemRoleProbe(retryBackoff: const Duration(milliseconds: 5));

  Future<void> probe(SystemRoleProbe p, String identity) => p.ensureProbed(baseUrl: baseUrl(), identity: identity);

  group('detection', () {
    test('a template that drops the system message is caught', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      await probe(p, 'KoboldCPP||mini-magnum.gguf');

      expect(p.verdictFor('KoboldCPP||mini-magnum.gguf'), isFalse);
      expect(p.isSystemDropped('KoboldCPP||mini-magnum.gguf'), isTrue);
      expect(received.length, 3);
      for (final r in received) {
        expect(r['max_tokens'], 1);
      }
    });

    test('a healthy template is not false-positived', () async {
      template = FakeTemplate.honorsSystem;
      final p = newProbe();
      await probe(p, 'KoboldCPP||gemma-4-31B.gguf');

      expect(p.verdictFor('KoboldCPP||gemma-4-31B.gguf'), isTrue);
      expect(p.isSystemDropped('KoboldCPP||gemma-4-31B.gguf'), isFalse);
    });
  });

  group('the control keeps a system message in every arm', () {
    test('a template that only bakes a DEFAULT PREAMBLE is not called a drop', () async {
      template = FakeTemplate.defaultPreambleWhenNoSystem;
      final p = newProbe();
      await probe(p, 'id');

      expect(p.verdictFor('id'), isTrue, reason: 'honored, not dropped');
      expect(p.isSystemDropped('id'), isFalse);
    });

    test('every arm sends a system message AND a user message', () async {
      template = FakeTemplate.honorsSystem;
      await probe(newProbe(), 'id');

      expect(received.length, 3);
      for (final r in received) {
        final roles = (r['messages'] as List).cast<Map>().map((m) => m['role']).toList();
        expect(roles, contains('system'));
        expect(roles, contains('user'));
      }
    });

    test('a template that drops AND bakes a preamble is still caught', () async {
      template = FakeTemplate.dropsSystemAlwaysPreamble;
      final p = newProbe();
      await probe(p, 'id');

      expect(p.isSystemDropped('id'), isTrue);
    });

    test('fixed per-request padding cannot change either verdict', () async {
      pad = 137;
      template = FakeTemplate.honorsSystem;
      final healthy = newProbe();
      await probe(healthy, 'id');
      expect(healthy.verdictFor('id'), isTrue);

      template = FakeTemplate.dropsSystem;
      final broken = newProbe();
      await probe(broken, 'id');
      expect(broken.verdictFor('id'), isFalse);
    });

    test('a template that TRUNCATES the system message reads as a drop', () async {
      template = FakeTemplate.truncatesSystem;
      truncateSystemAt = 10;
      final p = newProbe();
      await probe(p, 'id');

      expect(p.isSystemDropped('id'), isTrue);
    });

    test('a HALF-delivering template is reported inconclusive, not guessed', () async {
      template = FakeTemplate.truncatesSystem;
      truncateSystemAt =
          kSystemRoleProbeMarker.trim().split(RegExp(r'\s+')).length +
          (kSystemRoleProbeFiller.trim().split(RegExp(r'\s+')).length ~/ 2);
      final p = newProbe();
      await probe(p, 'id');

      expect(p.verdictFor('id'), isNull);
      expect(p.isSystemDropped('id'), isFalse);
    });

    test('a server whose usage never moves is reported inconclusive', () async {
      fault = FakeFault.constantUsage;
      template = FakeTemplate.honorsSystem;
      final p = newProbe();
      await probe(p, 'id');

      expect(p.verdictFor('id'), isNull);
      expect(p.isSystemDropped('id'), isFalse);
    });

    test('the filler clears the calibration floor with room to spare', () {
      final words = kSystemRoleProbeFiller.trim().split(RegExp(r'\s+')).length;
      expect(words, greaterThan(kSystemRoleProbeMinRefTokens * 3));
    });
  });

  group('fails open', () {
    test('a 5xx server leaves the backend untested, not degraded', () async {
      fault = FakeFault.serverError;
      final p = newProbe();
      await probe(p, 'id');
      expect(p.verdictFor('id'), isNull);
      expect(p.isSystemDropped('id'), isFalse);
    });

    test('a reply with no usage block leaves it untested', () async {
      template = FakeTemplate.dropsSystem;
      fault = FakeFault.noUsage;
      final p = newProbe();
      await probe(p, 'id');
      expect(p.verdictFor('id'), isNull);
      expect(p.isSystemDropped('id'), isFalse);
    });

    test('an unreachable backend leaves it untested', () async {
      final p = newProbe();
      await p.ensureProbed(baseUrl: 'http://127.0.0.1:1', identity: 'id');
      expect(p.verdictFor('id'), isNull);
    });
  });

  group('cost', () {
    test('a settled verdict is never re-probed', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      await probe(p, 'id');
      final after = received.length;
      await probe(p, 'id');
      await probe(p, 'id');
      expect(received.length, after);
    });

    test('a broken backend is retried but never per-turn', () async {
      fault = FakeFault.serverError;
      final p = newProbe();
      await probe(p, 'id');
      expect(received.length, kSystemRoleProbeMaxAttempts);

      for (var turn = 0; turn < 25; turn++) {
        await probe(p, 'id');
      }
      expect(received.length, kSystemRoleProbeMaxAttempts);
    });

    test('a backend still warming up at load is measured on the retry', () async {
      failFirstRequests = 1;
      template = FakeTemplate.dropsSystem;
      final p = newProbe();

      await probe(p, 'id'); // a single call, exactly as production makes it

      expect(p.verdictFor('id'), isFalse, reason: 'the second attempt got a real measurement');
      expect(received.length, 4, reason: '1 failed arm + a full 3-arm retry');
    });

    test('every arm runs through the caller\'s exclusive-access wrapper', () async {
      template = FakeTemplate.honorsSystem;
      var wrapped = 0;
      var insideWrapper = 0;
      await newProbe().ensureProbed(
        baseUrl: baseUrl(),
        identity: 'id',
        runExclusive: (body) async {
          wrapped++;
          insideWrapper++;
          expect(insideWrapper, 1);
          try {
            return await body();
          } finally {
            insideWrapper--;
          }
        },
      );
      expect(wrapped, 3);
      expect(received.length, 3);
    });

    test('reset re-arms an identity AND refunds its retry budget', () async {
      fault = FakeFault.serverError;
      final p = newProbe();
      for (var turn = 0; turn < 10; turn++) {
        await probe(p, 'id');
      }
      expect(received.length, kSystemRoleProbeMaxAttempts);
      expect(p.verdictFor('id'), isNull);

      p.reset('id');
      fault = FakeFault.none;
      template = FakeTemplate.dropsSystem;
      await probe(p, 'id');
      expect(p.verdictFor('id'), isFalse);
    });

    test('reset forgets a settled verdict (GGUF swapped at the same path)', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      await probe(p, 'id');
      expect(p.isSystemDropped('id'), isTrue);
      p.reset('id');
      expect(p.verdictFor('id'), isNull);
      template = FakeTemplate.honorsSystem;
      await probe(p, 'id');
      expect(p.verdictFor('id'), isTrue);
    });

    test('the identity key changes when EITHER model changes', () {
      final local = systemRoleIdentityFor(backendName: 'KoboldCPP', remoteModelName: '', modelPath: '/m/magnum.gguf');
      expect(
        local,
        isNot(systemRoleIdentityFor(backendName: 'KoboldCPP', remoteModelName: '', modelPath: '/m/gemma.gguf')),
      );
      expect(
        local,
        isNot(
          systemRoleIdentityFor(backendName: 'KoboldCPP', remoteModelName: 'some/remote', modelPath: '/m/magnum.gguf'),
        ),
      );
      expect(
        systemRoleIdentityFor(backendName: 'KoboldCPP', remoteModelName: '', modelPath: null),
        systemRoleIdentityFor(backendName: 'KoboldCPP', remoteModelName: '', modelPath: ''),
      );
    });

    test('verdicts are per backend+model identity', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      await probe(p, 'KoboldCPP||magnum.gguf');
      expect(p.isSystemDropped('KoboldCPP||magnum.gguf'), isTrue);
      expect(p.isSystemDropped('KoboldCPP||gemma.gguf'), isFalse);
    });
  });

  group('a reset really ends the probe it disowns', () {
    test('a probe already on the wire is cancelled, not merely forgotten', () async {
      responseDelay = const Duration(seconds: 5);
      template = FakeTemplate.dropsSystem;
      final p = newProbe();

      final running = probe(p, 'id');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(received.length, 1, reason: 'arm one is on the wire');

      p.reset('id');
      await running.timeout(
        const Duration(seconds: 2),
        onTimeout: () => fail('reset left the probe stuck on the wire'),
      );

      expect(
        p.verdictFor('id'),
        isNull,
        reason:
            'a verdict measured on a server we have forgotten must not '
            'land after the reset that forgot it',
      );
      expect(received.length, 1, reason: 'no further arms were issued');
    });

    test('the disowned probe cannot overwrite the one that replaced it', () async {
      responseDelay = const Duration(seconds: 5);
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      final disowned = probe(p, 'id');
      await Future<void>.delayed(const Duration(milliseconds: 60));

      p.reset('id');
      responseDelay = Duration.zero;
      template = FakeTemplate.honorsSystem;
      await probe(p, 'id');
      await disowned.timeout(const Duration(seconds: 2));

      expect(
        p.verdictFor('id'),
        isTrue,
        reason:
            'the loaded model honours the system role; the old '
            'measurement must not fold the card into the user turn',
      );
    });

    test('a measurement that COMPLETES after a reset is still discarded', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      var arms = 0;
      await p.ensureProbed(
        baseUrl: baseUrl(),
        identity: 'id',
        runExclusive: (body) async {
          final tokens = await body();
          if (++arms == 3) p.reset('id'); // the backend stops, right here
          return tokens;
        },
      );

      expect(p.verdictFor('id'), isNull, reason: 'this describes a model that is no longer loaded');
    });

    test('two overlapping calls run ONE probe, never two racing ones', () async {
      template = FakeTemplate.dropsSystem;
      final p = newProbe();
      final first = probe(p, 'id');
      final second = probe(p, 'id');
      await Future.wait([first, second]);

      expect(received.length, 3, reason: 'one probe, three arms — not six');
      expect(p.verdictFor('id'), isFalse);
    });
  });

  group('the fallback actually reaches the model', () {
    const card =
        'You are Malumbra, an old warden of the Oblivian hall.\nLinus is the '
        'human you are talking with.';

    Future<Map<String, dynamic>> stream({required bool fold}) async {
      await streamOpenAiChat(
        baseUrl(),
        const GenerationParams(prompt: 'Hello there.', systemPrompt: card),
        foldSystemIntoUser: fold,
      ).toList();
      return received.last;
    }

    test('without the fallback the card rides a system message', () async {
      final payload = await stream(fold: false);
      final messages = (payload['messages'] as List).cast<Map>();
      expect(messages.first['role'], 'system');
      expect(messages.first['content'], card);
      expect(messages.last['content'], 'Hello there.');
    });

    test('with the fallback the card rides the user message instead', () async {
      final payload = await stream(fold: true);
      final messages = (payload['messages'] as List).cast<Map>();
      expect(messages.any((m) => m['role'] == 'system'), isFalse);
      expect(messages.length, 1);
      final content = messages.single['content'] as String;
      expect(content, startsWith(card));
      expect(content, endsWith('Hello there.'));
    });

    test('the tools transport folds identically', () async {
      await postOpenAiChatWithTools(
        baseUrl(),
        const GenerationParams(prompt: 'Hello there.', systemPrompt: card),
        const [],
        foldSystemIntoUser: true,
      );
      final messages = (received.last['messages'] as List).cast<Map>();
      expect(messages.any((m) => m['role'] == 'system'), isFalse);
      expect(messages.single['content'], startsWith(card));
    });

    test('a multimodal turn keeps its image parts and their order', () {
      final folded = foldSystemIntoUserContent(card, const [
        {'type': 'text', 'text': 'What is this?'},
        {
          'type': 'image_url',
          'image_url': {'url': 'data:image/png;base64,AAA'},
        },
      ]);
      final parts = (folded as List).cast<Map>();
      expect(parts.length, 2);
      expect(parts[0]['type'], 'text');
      expect(parts[0]['text'], '$card\n\nWhat is this?');
      expect(parts[1]['type'], 'image_url');
    });

    test('an image-only turn gains a text part rather than losing the card', () {
      final folded = foldSystemIntoUserContent(card, const [
        {
          'type': 'image_url',
          'image_url': {'url': 'data:image/png;base64,AAA'},
        },
      ]);
      final parts = (folded as List).cast<Map>();
      expect(parts.length, 2);
      expect(parts[0]['text'], card);
      expect(parts[1]['type'], 'image_url');
    });
  });
}
