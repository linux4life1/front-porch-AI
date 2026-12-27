// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// TrustedRouter provider tests: address resolution, per-URL key vault
// isolation (including legacy keys and switching to oMLX), attribution
// headers scoped strictly to TrustedRouter (leaving OpenRouter chat intact
// and sending nothing to other hosts), /v1/key reachability checks,
// OpenAI-compatible payload shape, and desktop/web provider list parity.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/open_router/open_router.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/services/storage/settings/remote_provider.dart';
import 'package:front_porch_ai/services/web/facade/backend_facade.dart';
import 'package:front_porch_ai/ui/settings/widgets/remote_provider_bar.dart';

import '../golden/support/fakes.dart';
import '../golden/support/fakes_services.dart';

const _orKey = 'sk-or-openrouter-secret';
const _trKey = 'tr-trustedrouter-secret';
const _nanoKey = 'sk-nano-nanogpt-secret';
const _xaiKey = 'xai-secret-key';

void _mockPathProvider() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall call) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_tr_test_').path;
    }
    return null;
  });
}

Future<StorageService> _storage([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues(seed);
  final service = StorageService();
  await service.initialized;
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _mockPathProvider();

  group('TrustedRouter address and provider identity', () {
    test('resolves https://api.trustedrouter.com/v1 and rejects lookalikes', () {
      expect(kTrustedRouterApiV1, 'https://api.trustedrouter.com/v1');
      expect(remoteApiUrlIsTrustedRouter(kTrustedRouterApiV1), isTrue);
      expect(remoteApiUrlIsTrustedRouter('HTTPS://API.TRUSTEDROUTER.COM/v1/'), isTrue);
      expect(remoteApiUrlIsTrustedRouter('http://api.trustedrouter.com/v1'), isFalse);
      expect(remoteApiUrlIsTrustedRouter('https://trustedrouter.com/v1'), isFalse);
      expect(remoteApiUrlIsTrustedRouter('https://api.trustedrouter.com.evil.com/v1'), isFalse);
      expect(remoteApiUrlIsTrustedRouter(kOpenRouterApiV1), isFalse);
      expect(remoteApiUrlIsTrustedRouter(kNanoGptApiV1), isFalse);
      expect(remoteApiUrlIsTrustedRouter(kXaiApiV1), isFalse);
    });

    test('provider metadata, flags, and OpenRouter-only separation', () {
      final kind = resolveRemoteProviderKind(backendType: 'openRouter', url: kTrustedRouterApiV1);
      expect(kind, RemoteProviderKind.trustedRouter);
      expect(urlForRemoteProvider(kind), kTrustedRouterApiV1);
      expect(remoteProviderKindLabel(kind), 'TrustedRouter');
      expect(remoteProviderNeedsApiKey(kind), isTrue);
      expect(remoteProviderShowsUrlField(kind), isFalse);
      expect(resolveRemoteProviderKind(backendType: 'kobold', url: kTrustedRouterApiV1), RemoteProviderKind.kobold);
      expect(resolveRemoteProviderKind(backendType: 'omlx', url: kTrustedRouterApiV1), RemoteProviderKind.omlx);
      expect(isOpenRouterApiUrl(kTrustedRouterApiV1), isFalse);
      expect(isCapabilityMetadataProviderUrl(kTrustedRouterApiV1), isTrue);
    });
  });

  group('TrustedRouter key isolation', () {
    test('vault keeps TrustedRouter key separate from every other provider', () {
      final vault = RemoteApiKeyVault();
      vault.put(kOpenRouterApiV1, _orKey);
      vault.put(kTrustedRouterApiV1, _trKey);
      vault.put(kNanoGptApiV1, _nanoKey);
      vault.put(kXaiApiV1, _xaiKey);

      expect(vault.keyFor(kTrustedRouterApiV1), _trKey);
      expect(vault.keyFor('https://API.TRUSTEDROUTER.COM/v1/'), _trKey);
      expect(vault.keyFor(kOpenRouterApiV1), _orKey);
      expect(vault.keyFor(kNanoGptApiV1), _nanoKey);
      expect(vault.keyFor(kXaiApiV1), _xaiKey);
      expect(vault.keyFor('https://custom.example/v1'), isEmpty);

      final poisonedOr = RemoteApiKeyVault();
      expect(applyLegacySharedRemoteApiKey(vault: poisonedOr, activeUrl: kTrustedRouterApiV1, sharedKey: _orKey), isEmpty);
      expect(poisonedOr.keyFor(kTrustedRouterApiV1), isEmpty);
      expect(poisonedOr.keyFor(kOpenRouterApiV1), _orKey);

      final poisonedNano = RemoteApiKeyVault();
      expect(applyLegacySharedRemoteApiKey(vault: poisonedNano, activeUrl: kTrustedRouterApiV1, sharedKey: _nanoKey), isEmpty);
      expect(poisonedNano.keyFor(kTrustedRouterApiV1), isEmpty);
      expect(poisonedNano.keyFor(kNanoGptApiV1), _nanoKey);
    });

    test('switching providers and oMLX never leaks TrustedRouter key', () async {
      final storage = await _storage();
      await storage.backendSettings.setBackendType('openRouter');
      await storage.backendSettings.setRemoteApiUrl(kOpenRouterApiV1);
      await storage.backendSettings.setRemoteApiKey(_orKey);

      await storage.backendSettings.setRemoteApiUrl(kTrustedRouterApiV1);
      expect(storage.backendSettings.remoteApiKey, isEmpty);
      await storage.backendSettings.setRemoteApiKey(_trKey);
      await storage.backendSettings.setRemoteModelName('openai/gpt-4o');

      final remote = OpenRouterService();
      final provider = LLMProvider(KoboldService(storage), remote, storage, BackendManager(storage));
      addTearDown(provider.dispose);

      expect(remote.apiUrl, kTrustedRouterApiV1);
      expect(remote.apiKey, _trKey);

      // Switching to Nano-GPT must clear the TrustedRouter key from the wire.
      await storage.backendSettings.setRemoteApiUrl(kNanoGptApiV1);
      expect(remote.apiUrl, kNanoGptApiV1);
      expect(remote.apiKey, isEmpty);
      expect(remote.chatRequestHeaders.containsKey('Authorization'), isFalse);

      // Switching back restores TrustedRouter's key and never OpenRouter's.
      await storage.backendSettings.setRemoteApiUrl(kTrustedRouterApiV1);
      expect(remote.apiKey, _trKey);

      // Switching to oMLX must not send TrustedRouter's key to localhost:8000.
      await provider.setActiveBackend(BackendType.omlx);
      expect(remote.apiUrl, kOmlxApiUrl);
      expect(remote.apiKey, isEmpty);
      expect(remote.chatRequestHeaders.containsKey('Authorization'), isFalse);

      final alternate = provider.serviceForModel('mlx-community/test-model');
      expect(alternate, isA<OpenRouterService>());
      final alternateRemote = alternate as OpenRouterService;
      expect(alternateRemote.apiUrl, kOmlxApiUrl);
      expect(alternateRemote.apiKey, isEmpty);
    });

    test('web preview of TrustedRouter never borrows another provider key', () async {
      final storage = await _storage();
      await storage.backendSettings.setRemoteApiUrl(kOpenRouterApiV1);
      await storage.backendSettings.setRemoteApiKey(_orKey);

      final facade = BackendFacade(FakeLLMProvider(activeBackend: BackendType.openRouter), storage, FakeModelManager());
      final msg = await facade.testRemoteConnection(apiUrl: kTrustedRouterApiV1);
      expect(msg, contains('API key'));
      expect(storage.backendSettings.remoteApiKeyFor(kTrustedRouterApiV1), isEmpty);
      expect(storage.backendSettings.remoteApiKeyFor(kOpenRouterApiV1), _orKey);
    });
  });

  group('TrustedRouter attribution headers and reachability', () {
    test('attribution headers are sent only to TrustedRouter (chat keeps OpenRouter)', () {
      expect(trustedRouterAttributionHeaders(kTrustedRouterApiV1), const {'HTTP-Referer': kAppAttributionReferer, 'X-Title': kAppAttributionTitle});
      for (final other in [
        kOpenRouterApiV1,
        kNanoGptApiV1,
        kXaiApiV1,
        kLmStudioApiV1,
        kOmlxApiV1,
        'https://api.openai.com/v1',
        'https://custom.example/v1',
        'http://api.trustedrouter.com/v1',
        'https://api.trustedrouter.com.evil.com/v1',
      ]) {
        expect(trustedRouterAttributionHeaders(other), isEmpty, reason: '$other must not receive TrustedRouter attribution headers');
      }

      final trHeaders = OpenRouterService(apiUrl: kTrustedRouterApiV1, apiKey: _trKey, modelName: 'openai/gpt-4o').chatRequestHeaders;
      expect(trHeaders['X-Title'], 'Front Porch AI');
      expect(trHeaders['HTTP-Referer'], 'https://github.com/linux4life1/front-porch-AI');
      expect(trHeaders['Authorization'], 'Bearer $_trKey');

      final orHeaders = OpenRouterService(apiUrl: kOpenRouterApiV1, apiKey: _orKey, modelName: 'openai/gpt-4o').chatRequestHeaders;
      expect(orHeaders['X-Title'], 'Front Porch AI');
      expect(orHeaders['HTTP-Referer'], 'https://github.com/linux4life1/front-porch-AI');

      for (final url in [kNanoGptApiV1, kXaiApiV1, kLmStudioApiV1, kOmlxApiV1, 'https://api.openai.com/v1', 'https://custom.example/v1']) {
        final headers = OpenRouterService(apiUrl: url, apiKey: 'other-key', modelName: 'm').chatRequestHeaders;
        expect(headers.containsKey('X-Title'), isFalse, reason: url);
        expect(headers.containsKey('HTTP-Referer'), isFalse, reason: url);
      }
      expect(remoteChatAttributionHeaders(kTrustedRouterApiV1), isNotEmpty);
      expect(remoteChatAttributionHeaders(kNanoGptApiV1), isEmpty);
    });

    test('pingRemoteModels uses GET /v1/key for TrustedRouter and /models elsewhere', () async {
      final seen = <http.Request>[];
      final client = MockClient((request) async {
        seen.add(request);
        if (request.headers['Authorization'] == 'Bearer $_trKey') {
          return http.Response('{"data":{"label":"ok"}}', 200);
        }
        if (request.url.host == 'api.trustedrouter.com') {
          return http.Response('{"error":{"message":"Invalid API key"}}', 401);
        }
        return http.Response('{"data":[]}', 200);
      });

      final ok = await pingRemoteModels(apiUrl: kTrustedRouterApiV1, apiKey: _trKey, client: client);
      expect(ok.ok, isTrue);
      expect(seen.last.url.toString(), 'https://api.trustedrouter.com/v1/key');
      expect(seen.last.headers['X-Title'], 'Front Porch AI');
      expect(seen.last.headers['HTTP-Referer'], kAppAttributionReferer);
      expect(seen.last.headers['Authorization'], 'Bearer $_trKey');

      final bad = await pingRemoteModels(apiUrl: kTrustedRouterApiV1, apiKey: 'wrong-key', client: client);
      expect(bad.ok, isFalse);
      expect(bad.message, contains('Invalid API key'));

      final emptyKey = await pingRemoteModels(apiUrl: kTrustedRouterApiV1, apiKey: '', client: client);
      expect(emptyKey.ok, isFalse);
      expect(seen, hasLength(2));

      final nano = await pingRemoteModels(apiUrl: kNanoGptApiV1, apiKey: _nanoKey, client: client);
      expect(nano.ok, isTrue);
      expect(seen.last.url.toString(), 'https://nano-gpt.com/api/v1/models');
      expect(seen.last.headers.containsKey('X-Title'), isFalse);
      expect(seen.last.headers.containsKey('HTTP-Referer'), isFalse);
    });
  });

  group('TrustedRouter request payloads', () {
    setUp(() {
      clearReasoningEffortCatalog();
      clearReasoningEffortProbes();
    });

    test('chat payload uses reasoning_effort and omits OpenRouter-only fields', () {
      final withReasoning = openRouterChatPayload(
        const GenerationParams(prompt: 'hello', maxLength: 512, temperature: 0.7, topP: 0.9, reasoningEnabled: true, reasoningEffort: 'high'),
        apiUrl: kTrustedRouterApiV1,
        modelName: 'openai/o3-mini',
        stream: true,
      );
      expect(withReasoning['reasoning_effort'], 'high');
      for (final forbidden in ['reasoning', 'provider', 'plugins', 'models', 'transforms']) {
        expect(withReasoning.containsKey(forbidden), isFalse, reason: forbidden);
      }

      final withoutReasoning = openRouterChatPayload(
        const GenerationParams(prompt: 'hello', maxLength: 512, reasoningEnabled: false, reasoningMaxTokens: 0),
        apiUrl: kTrustedRouterApiV1,
        modelName: 'openai/gpt-4o',
        stream: true,
      );
      expect(withoutReasoning.containsKey('reasoning_effort'), isFalse);
      expect(withoutReasoning.containsKey('reasoning'), isFalse);
      expect(withoutReasoning.containsKey('provider'), isFalse);
    });

    test('tool calls and reasoning probes send X-Title and no provider routing', () async {
      final requests = <http.Request>[];
      final service = OpenRouterService(apiUrl: kTrustedRouterApiV1, apiKey: _trKey, modelName: 'openai/gpt-4o');
      service.httpClientFactory = () => MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'tool_calls': [
                    {
                      'function': {'name': 'add_memory', 'arguments': '{}'},
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final toolResp = await service.generateWithTools(
        const GenerationParams(prompt: 'record memory', maxLength: 256, reasoningEnabled: false, reasoningMaxTokens: 0),
        const [
          {
            'type': 'function',
            'function': {'name': 'add_memory'},
          },
        ],
      );
      expect(toolResp, isNotNull);
      expect(requests, hasLength(1));
      expect(requests.single.url.toString(), 'https://api.trustedrouter.com/v1/chat/completions');
      expect(requests.single.headers['X-Title'], 'Front Porch AI');
      expect(requests.single.headers['Authorization'], 'Bearer $_trKey');
      final toolBody = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(toolBody['tools'], isNotEmpty);
      for (final forbidden in ['provider', 'plugins', 'models', 'transforms', 'reasoning']) {
        expect(toolBody.containsKey(forbidden), isFalse, reason: forbidden);
      }

      http.Request? probeReq;
      await probeReasoningEfforts(
        model: 'openai/o3-mini',
        apiUrl: kTrustedRouterApiV1,
        apiKey: _trKey,
        client: MockClient((request) async {
          probeReq = request;
          return http.Response('{"error":{"message":"Invalid reasoning_effort. Supported values: low, medium, high"}}', 400);
        }),
      );
      expect(probeReq, isNotNull);
      expect(probeReq!.headers['X-Title'], 'Front Porch AI');
      final probeBody = jsonDecode(probeReq!.body) as Map<String, dynamic>;
      expect(probeBody.containsKey('reasoning_effort'), isTrue);
      expect(probeBody.containsKey('reasoning'), isFalse);

      var emptyKeyHits = 0;
      final emptyResult = await probeReasoningEfforts(
        model: 'openai/o4-mini',
        apiUrl: kTrustedRouterApiV1,
        apiKey: '',
        client: MockClient((_) async {
          emptyKeyHits++;
          return http.Response('{"error":{"message":"Unauthorized"}}', 401);
        }),
      );
      expect(emptyResult, isFalse);
      expect(emptyKeyHits, 0);
      expect(reasoningEffortIsToggleOnly('openai/o4-mini'), isFalse);

      final authFailResult = await probeReasoningEfforts(
        model: 'openai/o4-mini',
        apiUrl: kTrustedRouterApiV1,
        apiKey: 'bad-key',
        client: MockClient((_) async => http.Response('{"error":{"message":"Invalid API key"}}', 401)),
      );
      expect(authFailResult, isFalse);
      expect(reasoningEffortIsToggleOnly('openai/o4-mini'), isFalse);
      expect(reasoningEffortProbedModels(), isNot(contains('openai/o4-mini')));
    });
  });

  group('desktop and web provider list parity', () {
    test('RemoteProviderKind and web BACKEND_OPTIONS match in order, label, and URL', () {
      final tsPath = p.join('web_ui', 'src', 'backendOptions.ts');
      final tsSource = File(tsPath).readAsStringSync();
      final matches = RegExp(r"\{\s*id:\s*'([^']+)',\s*label:\s*'([^']+)',\s*backend:\s*'([^']+)'(?:,\s*url:\s*'([^']*)')?,\s*kind:\s*'([^']+)'\s*\}")
          .allMatches(tsSource)
          .toList();

      expect(matches, hasLength(RemoteProviderKind.values.length));

      for (var i = 0; i < RemoteProviderKind.values.length; i++) {
        final kind = RemoteProviderKind.values[i];
        final m = matches[i];
        final webLabel = m.group(2)!;
        final webBackend = m.group(3)!;
        final webUrl = m.group(4) ?? '';
        final dartBackend = switch (kind) {
          RemoteProviderKind.kobold => 'kobold',
          RemoteProviderKind.omlx => 'omlx',
          _ => 'openRouter',
        };
        expect(webLabel, remoteProviderKindLabel(kind));
        expect(webBackend, dartBackend);
        expect(webUrl, urlForRemoteProvider(kind) ?? '');
      }

      final labels = [for (final k in RemoteProviderKind.values) remoteProviderKindLabel(k)];
      expect(labels.indexOf('TrustedRouter'), labels.indexOf('OpenRouter') + 1);
    });

    testWidgets('RemoteProviderBar places TrustedRouter right after OpenRouter and selects it', (WidgetTester tester) async {
      RemoteProviderKind? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              child: RemoteProviderBar(selected: RemoteProviderKind.openRouter, showOmlx: true, onSelected: (k) => picked = k),
            ),
          ),
        ),
      );

      final barLabels = tester.widgetList<Text>(find.descendant(of: find.byType(RemoteProviderBar), matching: find.byType(Text))).map((t) => t.data).toList();
      expect(barLabels, [for (final k in RemoteProviderKind.values) remoteProviderKindLabel(k)]);

      await tester.tap(find.text('TrustedRouter'));
      await tester.pump();
      expect(picked, RemoteProviderKind.trustedRouter);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              child: RemoteProviderBar(selected: RemoteProviderKind.openRouter, remoteHostsOnly: true, onSelected: (k) => picked = k),
            ),
          ),
        ),
      );
      final remoteOnlyLabels = tester
          .widgetList<Text>(find.descendant(of: find.byType(RemoteProviderBar), matching: find.byType(Text)))
          .map((t) => t.data)
          .toList();
      expect(remoteOnlyLabels, ['OpenRouter', 'TrustedRouter', 'Nano-GPT', 'xAI', 'LM Studio', 'Custom']);
    });
  });
}
