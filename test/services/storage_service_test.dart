// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/storage/settings/memory_settings.dart';

/// Mock the path_provider plugin so StorageService._init() can resolve
/// getApplicationDocumentsDirectory() without a real platform channel.
void setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          // Use a temp directory that exists and is writable.
          final tmp = Directory.systemTemp.createTempSync('fpai_test_');
          return tmp.path;
        }
        return null;
      });
}

/// Helper: create a StorageService backed by an in-memory SharedPreferences
/// and wait for its async init to complete before returning.
Future<StorageService> createStorageService([
  Map<String, Object> initialValues = const {},
]) async {
  SharedPreferences.setMockInitialValues(initialValues);
  final service = StorageService();
  await service.initialized;
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  group('Core settings persistence', () {
    // One pass over every scalar setter, then one read of every key. Each setter
    // writes through to SharedPreferences and back into the live section object.
    test('scalar generation, backend and UI settings round-trip', () async {
      final svc = await createStorageService();
      await svc.generationSettings.setSystemPrompt('Custom prompt');
      await svc.generationSettings.setMinP(0.42);
      await svc.generationSettings.setTemperature(1.5);
      await svc.uiSettings.setBubbleOpacity(0.5);
      await svc.generationSettings.setRepeatPenalty(1.3);
      await svc.generationSettings.setRepeatPenaltyTokens(128);
      await svc.generationSettings.setXtcThreshold(0.25);
      await svc.generationSettings.setXtcProbability(0.8);
      await svc.generationSettings.setDynamicTempEnabled(true);
      await svc.generationSettings.setDynamicTempRange(1.2);
      await svc.generationSettings.setMaxLength(2048);
      await svc.generationSettings.setMinLength(50);
      await svc.backendSettings.setContextSize(16384);
      await svc.backendSettings.setGpuLayers(33);
      await svc.uiSettings.setTextScale(1.3);
      await svc.uiSettings.setChatBackground('forest.jpg');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('system_prompt'), 'Custom prompt');
      expect(prefs.getDouble('min_p'), 0.42);
      expect(prefs.getDouble('temperature'), 1.5);
      expect(prefs.getDouble('bubble_opacity'), 0.5);
      expect(prefs.getDouble('repeat_penalty'), 1.3);
      expect(prefs.getInt('repeat_penalty_tokens'), 128);
      expect(prefs.getDouble('xtc_threshold'), 0.25);
      expect(prefs.getDouble('xtc_probability'), 0.8);
      expect(prefs.getBool('dynamic_temp_enabled'), true);
      expect(prefs.getDouble('dynamic_temp_range'), 1.2);
      expect(prefs.getInt('max_length'), 2048);
      expect(prefs.getInt('min_length'), 50);
      expect(prefs.getInt('context_size'), 16384);
      expect(prefs.getInt('gpu_layers'), 33);
      expect(prefs.getDouble('text_scale'), 1.3);
      expect(prefs.getString('chat_background'), 'forest.jpg');

      // The live section objects reflect the same writes.
      expect(svc.generationSettings.systemPrompt, 'Custom prompt');
      expect(svc.generationSettings.minP, 0.42);
      expect(svc.generationSettings.temperature, 1.5);
      expect(svc.uiSettings.bubbleOpacity, 0.5);
      expect(svc.generationSettings.repeatPenalty, 1.3);
      expect(svc.generationSettings.repeatPenaltyTokens, 128);
      expect(svc.generationSettings.maxLength, 2048);
      expect(svc.backendSettings.contextSize, 16384);
      expect(svc.backendSettings.gpuLayers, 33);
    });

    test(
      'loadSavedPrompt applies the preset into generationSettings',
      () async {
        final svc = await createStorageService({
          'saved_prompts': '[{"name":"TestPrompt","content":"Hello {{char}}"}]',
        });
        svc.presetSettings.loadSavedPrompt('TestPrompt', (p) {
          svc.generationSettings.setSystemPrompt(p);
        });
        expect(svc.generationSettings.systemPrompt, contains('Hello {{char}}'));
      },
    );
  });

  group('Model selection persistence (Bug 1)', () {
    test(
      'last used model path persists, clears on null, survives restart',
      () async {
        final svc = await createStorageService();
        await svc.backendSettings.setLastUsedModelPath('/models/llama-7b.gguf');
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('last_used_model_path'),
          '/models/llama-7b.gguf',
        );
        expect(svc.backendSettings.lastUsedModelPath, '/models/llama-7b.gguf');

        // Simulate restart: a new service reads the same cached mock prefs.
        final svc2 = StorageService();
        await svc2.initialized;
        expect(svc2.backendSettings.lastUsedModelPath, '/models/llama-7b.gguf');
      },
    );

    test('setting the model path to null removes the key', () async {
      final svc = await createStorageService({
        'last_used_model_path': '/old/model.gguf',
      });
      await svc.backendSettings.setLastUsedModelPath(null);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('last_used_model_path'), isNull);
      expect(svc.backendSettings.lastUsedModelPath, isNull);
    });

    test('autostart backend persists', () async {
      final svc = await createStorageService();
      await svc.backendSettings.setAutostartBackend(false);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('autostart_backend'), false);
      expect(svc.backendSettings.autostartBackend, false);
    });
  });

  group('GPU acceleration persistence', () {
    test('every accelerator switch persists', () async {
      final svc = await createStorageService();
      await svc.backendSettings.setUseCublas(true);
      await svc.backendSettings.setUseVulkan(true);
      await svc.backendSettings.setUseMetal(true);
      await svc.backendSettings.setUseRocm(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('use_cublas'), true);
      expect(prefs.getBool('use_vulkan'), true);
      expect(prefs.getBool('use_metal'), true);
      expect(prefs.getBool('use_rocm'), true);
    });
  });

  group('Stop sequences persistence', () {
    test('set, add and remove all persist', () async {
      final svc = await createStorageService();
      final seqs = ['\\nUser:', '<END>'];
      await svc.generationSettings.setStopSequences(seqs);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('stop_sequences'), seqs);

      await svc.generationSettings.addStopSequence('CUSTOM_STOP');
      expect(prefs.getStringList('stop_sequences'), contains('CUSTOM_STOP'));
    });

    test('removing a sequence drops only that entry', () async {
      final svc = await createStorageService({
        'stop_sequences': ['A', 'B', 'C'],
      });
      await svc.generationSettings.removeStopSequence('B');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('stop_sequences'), isNot(contains('B')));
    });
  });

  group('External API settings persistence', () {
    // setBackendType clears the stored credential, so the key is written last.
    test('backend type, credentials and reasoning settings persist', () async {
      final svc = await createStorageService();
      await svc.backendSettings.setBackendType('openRouter');
      await svc.backendSettings.setRemoteApiUrl('https://custom.api/v1');
      await svc.backendSettings.setRemoteModelName('anthropic/claude-3');
      await svc.backendSettings.setReasoningEnabled(true);
      await svc.backendSettings.setReasoningEffort('high');
      await svc.backendSettings.setKoboldThinkingModel(true);
      await svc.backendSettings.setRemoteApiKey('sk-test-key');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('backend_type'), 'openRouter');
      expect(prefs.getString('remote_api_url'), 'https://custom.api/v1');
      expect(prefs.getString('remote_api_key'), 'sk-test-key');
      expect(prefs.getString('remote_model_name'), 'anthropic/claude-3');
      expect(prefs.getBool('reasoning_enabled'), true);
      expect(prefs.getString('reasoning_effort'), 'high');
      expect(prefs.getBool('kobold_thinking_model'), true);
    });
  });

  group('Display buffer settings persistence', () {
    test('display buffer switch and both tunables persist', () async {
      final svc = await createStorageService();
      await svc.uiSettings.setDisplayBufferEnabled(false);
      await svc.uiSettings.setTargetDisplayTps(12.0);
      await svc.uiSettings.setBufferDurationSeconds(5.0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('display_buffer_enabled'), false);
      expect(prefs.getDouble('target_display_tps'), 12.0);
      expect(prefs.getDouble('buffer_duration_seconds'), 5.0);
    });
  });

  group('TTS settings persistence', () {
    test('TTS switches, engine and voice settings persist', () async {
      final svc = await createStorageService();
      await svc.ttsSettings.setTtsEnabled(true);
      await svc.ttsSettings.setTtsEngine('openai');
      await svc.ttsSettings.setTtsVoiceModel('af_heart');
      await svc.ttsSettings.setTtsSpeechRate(1.5);
      await svc.ttsSettings.setTtsAutoPlay(true);
      await svc.ttsSettings.setOpenaiTtsApiKey('test-key');
      await svc.ttsSettings.setOpenaiTtsModel('tts-1-hd');
      await svc.ttsSettings.setOpenaiTtsBaseUrl('https://custom.tts/v1');
      await svc.ttsSettings.setElevenlabsApiKey('el-key');
      await svc.ttsSettings.setElevenlabsModel('eleven_turbo_v2');
      await svc.ttsSettings.setTtsNarrateQuotedOnly(true);
      await svc.ttsSettings.setTtsIgnoreAsterisks(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('tts_enabled'), true);
      expect(prefs.getString('tts_engine'), 'openai');
      expect(prefs.getString('tts_voice_model'), 'af_heart');
      expect(prefs.getDouble('tts_speech_rate'), 1.5);
      expect(prefs.getBool('tts_auto_play'), true);
      expect(prefs.getString('openai_tts_api_key'), 'test-key');
      expect(prefs.getString('openai_tts_model'), 'tts-1-hd');
      expect(prefs.getString('openai_tts_base_url'), 'https://custom.tts/v1');
      expect(prefs.getString('elevenlabs_api_key'), 'el-key');
      expect(prefs.getString('elevenlabs_model'), 'eleven_turbo_v2');
      expect(prefs.getBool('tts_narrate_quoted_only'), true);
      expect(prefs.getBool('tts_ignore_asterisks'), true);
    });

    test('Elevenlabs knobs clamp to their ranges and persist', () async {
      final svc = await createStorageService();
      await svc.ttsSettings.setElevenlabsStability(1.5); // clamps to 1.0
      await svc.ttsSettings.setElevenlabsSimilarity(-0.3); // clamps to 0.0
      await svc.ttsSettings.setElevenlabsStyle(0.75);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('elevenlabs_stability'), 1.0);
      expect(prefs.getDouble('elevenlabs_similarity'), 0.0);
      expect(prefs.getDouble('elevenlabs_style'), 0.75);
    });

    test('concurrency and director delay clamp and persist', () async {
      final svc = await createStorageService();
      await svc.ttsSettings.setTtsConcurrency(999); // clamps to 8
      await svc.ttsSettings.setDirectorDelay(100.0); // clamps to 60.0
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('tts_concurrency'), 8);
      expect(prefs.getDouble('director_delay'), 60.0);
    });
  });

  group('STT settings persistence', () {
    test('STT switches, model and call settings persist', () async {
      final svc = await createStorageService();
      await svc.sttSettings.setSttEnabled(true);
      await svc.sttSettings.setWhisperModel('small.en');
      await svc.sttSettings.setAutoSendTranscription(true);
      await svc.sttSettings.setSelectedMicId('mic-123');
      await svc.sttSettings.setCallModelName('voice-model');
      await svc.sttSettings.setCallSystemPrompt('Be brief.');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('stt_enabled'), true);
      expect(prefs.getString('whisper_model'), 'small.en');
      expect(prefs.getBool('auto_send_transcription'), true);
      expect(prefs.getString('selected_mic_id'), 'mic-123');
      expect(prefs.getString('call_model_name'), 'voice-model');
      expect(prefs.getString('call_system_prompt'), 'Be brief.');
    });

    test('setting the mic id to null removes the key', () async {
      final svc = await createStorageService({'selected_mic_id': 'old'});
      await svc.sttSettings.setSelectedMicId(null);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('selected_mic_id'), isNull);
    });

    test('call buffer sentences clamps and persists', () async {
      final svc = await createStorageService();
      await svc.sttSettings.setCallBufferSentences(15); // clamps to 10
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('call_buffer_sentences'), 10);
    });
  });

  group('UI preferences persistence', () {
    test('sort mode persists and grid scale clamps', () async {
      final svc = await createStorageService();
      await svc.uiSettings.setSortMode('recent');
      await svc.uiSettings.setGridScale(600.0); // clamps to 450
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sort_mode'), 'recent');
      expect(prefs.getDouble('grid_scale'), 450.0);
    });
  });

  group('Image generation settings persistence', () {
    test('image gen backend, prompt and sampler settings persist', () async {
      final svc = await createStorageService();
      await svc.imageGenSettings.setImageGenEnabled(true);
      await svc.imageGenSettings.setImageGenBackend('a1111');
      await svc.imageGenSettings.setLocalImageGenUrl(
        'http://192.168.1.100:7860',
      );
      await svc.imageGenSettings.setImageGenModel('dall-e-3');
      await svc.imageGenSettings.setImageGenSize('512x512');
      await svc.imageGenSettings.setImageGenNegativePrompt('ugly, bad anatomy');
      await svc.imageGenSettings.setImageGenStyle('anime');
      await svc.imageGenSettings.setImageGenPromptParadigm('tags');
      await svc.imageGenSettings.setImageGenLora('myLora.safetensors');
      await svc.imageGenSettings.setImageGenSteps(30);
      await svc.imageGenSettings.setImageGenCfgScale(9.5);
      await svc.imageGenSettings.setImageGenSampler('DPM++ 2M');
      await svc.imageGenSettings.setImageGenSeed(12345);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('image_gen_enabled'), true);
      expect(prefs.getString('image_gen_backend'), 'a1111');
      expect(
        prefs.getString('local_image_gen_url'),
        'http://192.168.1.100:7860',
      );
      expect(prefs.getString('image_gen_model'), 'dall-e-3');
      expect(prefs.getString('image_gen_size'), '512x512');
      expect(prefs.getString('image_gen_negative_prompt'), 'ugly, bad anatomy');
      expect(prefs.getString('image_gen_style'), 'anime');
      expect(prefs.getString('image_gen_prompt_paradigm'), 'tags');
      expect(prefs.getString('image_gen_lora'), 'myLora.safetensors');
      expect(prefs.getInt('image_gen_steps'), 30);
      expect(prefs.getDouble('image_gen_cfg_scale'), 9.5);
      expect(prefs.getString('image_gen_sampler'), 'DPM++ 2M');
      expect(prefs.getInt('image_gen_seed'), 12345);
    });

    test('lora weight clamps to 1.0 and persists', () async {
      final svc = await createStorageService();
      await svc.imageGenSettings.setImageGenLoraWeight(1.5); // clamps to 1.0
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('image_gen_lora_weight'), 1.0);
    });

    test('drawThings gRPC settings persist', () async {
      final svc = await createStorageService();
      await svc.imageGenSettings.setDrawThingsGrpcHost('10.0.0.5');
      await svc.imageGenSettings.setDrawThingsGrpcPort(7860);
      await svc.imageGenSettings.setDrawThingsSampler(5);
      await svc.imageGenSettings.setDrawThingsShift(2.5);
      await svc.imageGenSettings.setDrawThingsSeedMode(1);
      await svc.imageGenSettings.setDrawThingsTeaCache(true);
      await svc.imageGenSettings.setDrawThingsCfgZeroStar(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('draw_things_grpc_host'), '10.0.0.5');
      expect(prefs.getInt('draw_things_grpc_port'), 7860);
      expect(prefs.getInt('draw_things_sampler'), 5);
      expect(prefs.getDouble('draw_things_shift'), 2.5);
      expect(prefs.getInt('draw_things_seed_mode'), 1);
      expect(prefs.getBool('draw_things_tea_cache'), true);
      expect(prefs.getBool('draw_things_cfg_zero_star'), true);
    });
  });

  group('Web server settings persistence', () {
    // The legacy web-server PIN was removed in the web UI rewrite (replaced by a
    // real account: Argon2id password + optional TOTP). No PIN setting to test.
    test('web server switch and port persist', () async {
      final svc = await createStorageService();
      await svc.webServerSettings.setWebServerEnabled(true);
      await svc.webServerSettings.setWebServerPort(9090);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('web_server_enabled'), true);
      expect(prefs.getInt('web_server_port'), 9090);
    });
  });

  group('Group presence context persistence', () {
    test('starts off and survives a reload', () async {
      final svc = await createStorageService();
      expect(svc.memorySettings.groupPresenceContextEnabled, false);
      await svc.memorySettings.setGroupPresenceContextEnabled(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('group_presence_context_enabled'), true);
      final reloaded = MemorySettings()
        ..initializeBase(prefs, () {})
        ..load();
      expect(reloaded.groupPresenceContextEnabled, true);
    });
  });

  group('Journal settings persistence', () {
    test(
      'journal starts enabled, then switch and tunables persist clamped',
      () async {
        final svc = await createStorageService();
        expect(svc.memorySettings.journalEnabled, true);

        await svc.memorySettings.setJournalEnabled(false);
        await svc.memorySettings.setJournalInterval(1); // clamps to 3
        await svc.memorySettings.setJournalMaxCards(5000); // clamps to 1000
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('journal_enabled'), false);
        expect(prefs.getInt('journal_interval'), 3);
        expect(prefs.getInt('journal_max_cards'), 1000);
      },
    );
  });

  group('Banned phrases persistence', () {
    test('phrases persist as JSON and empty strings are filtered', () async {
      final svc = await createStorageService();
      await svc.realismSettings.setBannedPhrases(['delve', 'a testament to']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('banned_phrases'), isNotNull);
      expect(svc.realismSettings.bannedPhrases, ['delve', 'a testament to']);

      await svc.realismSettings.setBannedPhrases([
        'valid',
        '',
        'also valid',
        '',
      ]);
      expect(svc.realismSettings.bannedPhrases, ['valid', 'also valid']);
    });
  });

  group('RAG memory settings persistence', () {
    test('RAG switch, counts and embedding source persist clamped', () async {
      final svc = await createStorageService();
      await svc.memorySettings.setRagEnabled(true);
      await svc.memorySettings.setRagRetrievalCount(100); // clamps to 50
      await svc.memorySettings.setRagWindowSize(1); // clamps to 2
      await svc.memorySettings.setRagEmbeddingSource('kobold');
      await svc.memorySettings.setRagEmbeddingModel('custom-embed');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('rag_enabled'), true);
      expect(prefs.getInt('rag_retrieval_count'), 50);
      expect(prefs.getInt('rag_window_size'), 2);
      expect(prefs.getString('rag_embedding_source'), 'kobold');
      expect(prefs.getString('rag_embedding_model'), 'custom-embed');
    });
  });

  group('Character evolution settings persistence', () {
    test(
      'evolution switch persists and growth interval clamps both ways',
      () async {
        final svc = await createStorageService();
        await svc.memorySettings.setCharacterEvolutionEnabled(true);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('character_evolution_enabled'), true);

        await svc.memorySettings.setGrowthInterval(1); // clamps to 2
        expect(prefs.getInt('growth_interval'), 2);
        await svc.memorySettings.setGrowthInterval(50); // clamps to 20
        expect(prefs.getInt('growth_interval'), 20);
      },
    );
  });

  group('Boons & Bogies settings', () {
    test(
      'ships off with rolls and popups on, and each switch persists',
      () async {
        final svc = await createStorageService();
        expect(svc.memorySettings.boonsBogiesEnabled, isFalse);
        expect(svc.memorySettings.bogeyRollsEnabled, isTrue);
        expect(svc.memorySettings.milestonePopupsEnabled, isTrue);

        await svc.memorySettings.setBoonsBogiesEnabled(true);
        await svc.memorySettings.setBogeyRollsEnabled(false);
        await svc.memorySettings.setMilestonePopupsEnabled(false);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('boons_bogies_enabled'), true);
        expect(prefs.getBool('bogey_rolls_enabled'), false);
        expect(prefs.getBool('milestone_popups_enabled'), false);
      },
    );
  });

  group('Realism engine settings persistence', () {
    test('one-shot eval switch persists', () async {
      final svc = await createStorageService();
      await svc.realismSettings.setRealismOneShotEval(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('realism_one_shot_eval'), true);
    });
  });

  group('Custom models path persistence', () {
    test('path persists, and null or empty both remove the key', () async {
      final svc = await createStorageService();
      await svc.setCustomModelsPath('/external/models');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('custom_models_path'), '/external/models');

      await svc.setCustomModelsPath(null);
      expect(prefs.getString('custom_models_path'), isNull);

      await svc.setCustomModelsPath('');
      expect(prefs.getString('custom_models_path'), isNull);
    });
  });

  group('Saved prompts persistence', () {
    test('save then delete removes the prompt', () async {
      final svc = await createStorageService();
      await svc.presetSettings.savePrompt('Test Prompt', 'Test content');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('saved_prompts'), isNotNull);
      expect(
        svc.presetSettings.savedPrompts.any((p) => p['name'] == 'Test Prompt'),
        true,
      );

      await svc.presetSettings.savePrompt('Temp', 'content');
      await svc.presetSettings.deleteSavedPrompt('Temp');
      expect(
        svc.presetSettings.savedPrompts.any((p) => p['name'] == 'Temp'),
        false,
      );
    });
  });

  group('notifyListeners is called on setter', () {
    test('both a generation and a backend setter notify listeners', () async {
      final svc = await createStorageService();
      int callCount = 0;
      svc.addListener(() => callCount++);
      await svc.generationSettings.setTemperature(0.9);
      expect(callCount, greaterThanOrEqualTo(1));

      final before = callCount;
      await svc.backendSettings.setLastUsedModelPath('/model.gguf');
      expect(callCount, greaterThan(before));
    });
  });

  // kcppsModelPath / kcppsMmprojPath feed the vision-capability resolver
  // (a preset-owned model must be interrogatable even though
  // lastUsedModelPath stays empty in preset mode).
  group('Active .kcpps preset getters', () {
    File writeKcpps(Map<String, Object> json) {
      final dir = Directory.systemTemp.createTempSync('fpai_kcpps_');
      return File('${dir.path}/preset.kcpps')
        ..writeAsStringSync(jsonEncode(json));
    }

    test(
      'model_param wins, model is the fallback, blanks and null read as absent',
      () async {
        final svc = await createStorageService();
        final both = writeKcpps({
          'model_param': '/models/a.gguf',
          'model': '/models/b.gguf',
          'mmproj': '/models/proj.gguf',
        });
        await svc.backendSettings.setActiveKcppsPath(both.path);
        expect(svc.backendSettings.kcppsModelPath, '/models/a.gguf');
        expect(svc.backendSettings.kcppsMmprojPath, '/models/proj.gguf');
        expect(svc.backendSettings.kcppsHasModel, isTrue);

        final fallback = writeKcpps({'model': '/models/b.gguf'});
        await svc.backendSettings.setActiveKcppsPath(fallback.path);
        expect(svc.backendSettings.kcppsModelPath, '/models/b.gguf');
        expect(svc.backendSettings.kcppsMmprojPath, isNull);

        final blank = writeKcpps({'model_param': '  ', 'mmproj': ''});
        await svc.backendSettings.setActiveKcppsPath(blank.path);
        expect(svc.backendSettings.kcppsModelPath, isNull);
        expect(svc.backendSettings.kcppsHasModel, isFalse);
        expect(svc.backendSettings.kcppsMmprojPath, isNull);

        await svc.backendSettings.setActiveKcppsPath(null);
        expect(svc.backendSettings.kcppsModelPath, isNull);
        expect(svc.backendSettings.kcppsMmprojPath, isNull);
      },
    );

    test('kcppsModelFileExists reflects the referenced file on disk', () async {
      final svc = await createStorageService();
      final dir = Directory.systemTemp.createTempSync('fpai_kcpps_');
      final model = File('${dir.path}/real.gguf')..writeAsBytesSync([0]);
      final kcpps = File('${dir.path}/preset.kcpps')
        ..writeAsStringSync(jsonEncode({'model_param': model.path}));
      await svc.backendSettings.setActiveKcppsPath(kcpps.path);
      expect(svc.backendSettings.kcppsModelFileExists, isTrue);
      model.deleteSync();
      expect(svc.backendSettings.kcppsModelFileExists, isFalse);
    });
  });
}
