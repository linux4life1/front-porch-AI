// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Mock-HTTP tests for TrustedRouter's OpenRouter-shaped model catalog:
// requests ?output_modalities=text without requiring an API key, sends
// attribution headers only to TrustedRouter, keeps every text-producing
// model (including multimodal text+image models), drops image/audio/video/
// embeddings models, parses pricing, and feeds VisionSupportResolver.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/open_router/open_router.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';

final Map<String, dynamic> _trimmedTrustedRouterCatalog = {
  'data': [
    {
      'id': 'anthropic/claude-sonnet-4',
      'name': 'Anthropic: Claude Sonnet 4',
      'created': 1747872000,
      'description': 'Text and vision model.',
      'context_length': 200000,
      'architecture': {
        'input_modalities': ['text', 'image'],
        'output_modalities': ['text'],
      },
      'pricing': {'prompt': '0.000003', 'completion': '0.000015'},
      'top_provider': {'context_length': 200000, 'max_completion_tokens': 64000},
      'supported_parameters': ['tools', 'tool_choice', 'reasoning_effort', 'temperature'],
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'openai/gpt-4o-mini',
      'name': 'OpenAI: GPT-4o Mini',
      'created': 1721260800,
      'description': 'Compact chat model.',
      'context_length': 128000,
      'architecture': {
        'input_modalities': ['text'],
        'output_modalities': ['text'],
      },
      'pricing': {'prompt': '0.00000015', 'completion': '0.0000006'},
      'top_provider': {'context_length': 128000},
      'supported_parameters': ['temperature', 'top_p'],
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'google/gemini-2.5-flash-image-preview',
      'name': 'Google: Gemini 2.5 Flash Multimodal',
      'created': 1740000000,
      'description': 'Produces both text and images.',
      'context_length': 65536,
      'architecture': {
        'input_modalities': ['text', 'image'],
        'output_modalities': ['text', 'image'],
      },
      'pricing': {'prompt': '0.0000003', 'completion': '0.0000025'},
      'top_provider': {'context_length': 65536},
      'supported_parameters': ['temperature'],
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'meta-llama/llama-3.3-70b-instruct',
      'name': 'Meta: Llama 3.3 70B Instruct',
      'created': 1733443200,
      'description': 'Open-weights text model.',
      'context_length': 131072,
      'architecture': {
        'input_modalities': ['text'],
        'output_modalities': ['text'],
      },
      'pricing': {'prompt': '0.0000004', 'completion': '0.0000008'},
      'top_provider': {'context_length': 131072},
      'supported_parameters': ['tools', 'tool_choice'],
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'black-forest-labs/flux-1.1-pro',
      'name': 'FLUX 1.1 Pro',
      'created': 1727827200,
      'description': 'Image generation model.',
      'context_length': 0,
      'architecture': {
        'input_modalities': ['text'],
        'output_modalities': ['image'],
      },
      'pricing': {'prompt': '0', 'completion': '0'},
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'openai/tts-1',
      'name': 'OpenAI: TTS-1',
      'created': 1699228800,
      'description': 'Audio synthesis model.',
      'context_length': 0,
      'architecture': {
        'input_modalities': ['text'],
        'output_modalities': ['audio'],
      },
      'pricing': {'prompt': '0', 'completion': '0'},
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'runway/gen-4',
      'name': 'Runway: Gen-4',
      'created': 1743379200,
      'description': 'Video generation model.',
      'context_length': 0,
      'architecture': {
        'input_modalities': ['text', 'image'],
        'output_modalities': ['video'],
      },
      'pricing': {'prompt': '0', 'completion': '0'},
      'trustedrouter': {'enclave': 'tdx'},
    },
    {
      'id': 'openai/text-embedding-3-large',
      'name': 'OpenAI: Text Embedding 3 Large',
      'created': 1706140800,
      'description': 'Embedding model.',
      'context_length': 8191,
      'architecture': {
        'input_modalities': ['text'],
        'output_modalities': ['embeddings'],
      },
      'pricing': {'prompt': '0.00000013', 'completion': '0'},
      'trustedrouter': {'enclave': 'tdx'},
    },
  ],
};

void main() {
  group('TrustedRouter model catalog', () {
    test('fetches public text models without a key, keeps all text models, and drops non-text rows', () async {
      http.Request? captured;
      var reachableCalled = false;

      final models = await fetchOpenAiModelCatalog(
        url: kTrustedRouterApiV1,
        key: '',
        clientFactory: () => MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode(_trimmedTrustedRouterCatalog), 200);
        }),
        onReachable: ({required String apiUrl, required String apiKey}) {
          reachableCalled = true;
        },
      );

      expect(captured, isNotNull);
      expect(captured!.url.toString(), 'https://api.trustedrouter.com/v1/models?output_modalities=text');
      expect(captured!.headers.containsKey('Authorization'), isFalse);
      expect(captured!.headers['X-Title'], kAppAttributionTitle);
      expect(captured!.headers['HTTP-Referer'], kAppAttributionReferer);
      expect(reachableCalled, isFalse, reason: 'public /models does not authenticate an API key');

      expect(models.map((m) => m.id).toList(), [
        'anthropic/claude-sonnet-4',
        'google/gemini-2.5-flash-image-preview',
        'meta-llama/llama-3.3-70b-instruct',
        'openai/gpt-4o-mini',
      ]);

      final sonnet = models.firstWhere((m) => m.id == 'anthropic/claude-sonnet-4');
      expect(sonnet.name, 'Anthropic: Claude Sonnet 4');
      expect(sonnet.promptCostPerMillion, closeTo(3.0, 1e-6));
      expect(sonnet.completionCostPerMillion, closeTo(15.0, 1e-6));
    });

    test('sends key and attribution headers to TrustedRouter, and no X-Title to other catalogs', () async {
      final requests = <http.Request>[];
      http.Client mockFactory() => MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'vendor/chat-model',
                'name': 'Chat Model',
                'architecture': {
                  'input_modalities': ['text'],
                  'output_modalities': ['text'],
                },
              },
            ],
          }),
          200,
        );
      });

      await fetchOpenAiModelCatalog(url: kTrustedRouterApiV1, key: 'tr-only-key', clientFactory: mockFactory);
      await fetchOpenAiModelCatalog(url: kNanoGptApiV1, key: 'sk-nano-only-key', clientFactory: mockFactory);
      await fetchOpenAiModelCatalog(url: kOpenRouterApiV1, key: 'sk-or-only-key', clientFactory: mockFactory);

      expect(requests, hasLength(3));
      expect(requests[0].headers['Authorization'], 'Bearer tr-only-key');
      expect(requests[0].headers['X-Title'], kAppAttributionTitle);
      expect(requests[0].headers['HTTP-Referer'], kAppAttributionReferer);

      expect(requests[1].url.toString(), 'https://nano-gpt.com/api/v1/models');
      expect(requests[1].headers['Authorization'], 'Bearer sk-nano-only-key');
      expect(requests[1].headers.containsKey('X-Title'), isFalse);
      expect(requests[1].headers.containsKey('HTTP-Referer'), isFalse);

      expect(requests[2].url.toString(), 'https://openrouter.ai/api/v1/models');
      expect(requests[2].headers['Authorization'], 'Bearer sk-or-only-key');
      expect(requests[2].headers.containsKey('X-Title'), isFalse);
      expect(requests[2].headers.containsKey('HTTP-Referer'), isFalse);
    });

    test('VisionSupportResolver reads TrustedRouter vision and tool metadata', () async {
      final resolver = VisionSupportResolver.instance;
      final previousFactory = resolver.httpClientFactory;
      final seen = <http.Request>[];
      resolver.clear();
      resolver.httpClientFactory = () => MockClient((request) async {
        seen.add(request);
        return http.Response(jsonEncode(_trimmedTrustedRouterCatalog), 200);
      });
      addTearDown(() {
        resolver.clear();
        resolver.httpClientFactory = previousFactory;
      });

      final multimodal = await resolver.capabilitiesForRemote(apiUrl: kTrustedRouterApiV1, apiKey: 'tr-meta-key', modelName: 'anthropic/claude-sonnet-4');
      final textOnly = await resolver.capabilitiesForRemote(apiUrl: kTrustedRouterApiV1, apiKey: 'tr-meta-key', modelName: 'openai/gpt-4o-mini');

      expect(multimodal, isNotNull);
      expect(multimodal!.vision, isTrue);
      expect(multimodal.toolCalling, isTrue);
      expect(textOnly, isNotNull);
      expect(textOnly!.vision, isFalse);
      expect(textOnly.toolCalling, isFalse);
      expect(seen, isNotEmpty);
      expect(seen.first.url.toString(), 'https://api.trustedrouter.com/v1/models?output_modalities=text');
      expect(seen.first.headers['X-Title'], kAppAttributionTitle);
      expect(seen.first.headers['HTTP-Referer'], kAppAttributionReferer);

      // Without an API key, a catalog miss must not fall through to a chat-completion vision probe.
      final keylessRequests = <http.Request>[];
      resolver.clear();
      resolver.httpClientFactory = () => MockClient((request) async {
        keylessRequests.add(request);
        return http.Response('{"data":[]}', 200);
      });
      final unknownSupport = await resolver.resolveRemote(apiUrl: kTrustedRouterApiV1, apiKey: '', modelName: 'unknown/model');
      expect(unknownSupport.source, VisionSource.unknown);
      expect(keylessRequests.where((r) => r.url.path.endsWith('/chat/completions')), isEmpty);
    });

    test('isTextOutputModelEntry classifies output_modalities and legacy modality strings', () {
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['text'],
          },
        }),
        isTrue,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['text', 'image'],
          },
        }),
        isTrue,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['image'],
          },
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['audio'],
          },
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['video'],
          },
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {
            'output_modalities': ['embeddings'],
          },
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {'output_modalities': <String>[]},
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {'modality': 'text->embeddings'},
        }),
        isFalse,
      );
      expect(
        isTextOutputModelEntry({
          'architecture': {'modality': 'text+image->text'},
        }),
        isTrue,
      );
      expect(isTextOutputModelEntry({'id': 'plain-local-model'}), isTrue);
    });
  });
}
