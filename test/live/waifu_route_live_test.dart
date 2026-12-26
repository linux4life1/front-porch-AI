// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['kobold_live'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'live_engine.dart';

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu_model_route.dart';

const _slow = Timeout(Duration(minutes: 10));

class _Engine extends BackendManager {
  _Engine(super.storage, this.exe);
  final String exe;

  @override
  String? get backendPath => exe;
}

void main() {
  late Directory root;
  late StorageService storage;
  late KoboldService kobold;
  late LLMProvider provider;
  late String exe;
  late int port;

  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    final temp = await Directory.systemTemp.createTemp('fpai swap live');
    root = Directory(temp.resolveSymbolicLinksSync());
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return call.method == 'getApplicationDocumentsDirectory'
              ? root.path
              : null;
        });
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    await storage.initialized;
    final b = storage.backendSettings;
    await b.setBackendType('kobold');
    await b.setUseVulkan(true);
    await b.setGpuLayers(99);
    await b.setContextSize(4096);
    await b.setLastUsedModelPath(liveEngineModel);

    kobold = KoboldService(storage);
    exe = await copyEngineInto(storage.binDir);
    port = await freePort();
    kobold.setBaseUrl('http://127.0.0.1:$port');
    provider = LLMProvider(
      kobold,
      OpenRouterService(apiUrl: '', apiKey: '', modelName: ''),
      storage,
      _Engine(storage, exe),
    );

    expect((await kobold.launch(exe, port: port)).started, isTrue);
    await waitForLiveModel(port);
    for (var i = 0; i < 120 && !kobold.modelReady; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(kobold.modelReady, isTrue);
    expect(await liveContextSize(port), 4096);
  });

  tearDown(() async {
    await kobold.stopKobold();
    provider.dispose();
    await stopLiveEnginesUnder(root);
    await root.delete(recursive: true);
  });

  final second = Platform.environment['KOBOLD_LIVE_SECOND_MODEL'] ?? '';
  test(
    'a teammate borrows a second model and restores chat even after a failed turn',
    () async {
      final s =
          WaifuSession(
              folderRoot: root.path,
              coworker: CharacterCard(name: 'Clover'),
            )
            ..addMember(CharacterCard(name: 'Luna'))
            ..selectMember(1)
            ..configure(1, StudioRole.tester, second);
      final route = WaifuModelRoute(s, provider, storage, () => [second]);
      var ran = false;
      await expectLater(
        route.run(() async {
          expect(
            await liveLoadedModel(port),
            contains(p.basenameWithoutExtension(second)),
          );
          expect(storage.backendSettings.lastUsedModelPath, liveEngineModel);
          final another = WaifuModelRoute(s, provider, storage, () => [second]);
          await expectLater(
            another.run(() async {
              fail('An overlapping route must not dispatch.');
            }, print),
            throwsStateError,
          );
          final completion = await livePost(port, '/v1/completions', {
            'prompt': 'def add(a,b):',
            'max_tokens': 8,
          });
          expect(completion, isA<Map>());
          expect((completion as Map)['choices'], isNotEmpty);
          ran = true;
          throw StateError('interrupted');
        }, print),
        throwsA(
          isA<StateError>().having((e) => e.message, 'reason', 'interrupted'),
        ),
      );
      expect(ran, isTrue);
      expect(
        await liveLoadedModel(port),
        contains(p.basenameWithoutExtension(liveEngineModel)),
      );
      s.selectMember(0);
      await route.run(() async {
        expect(kobold.loadedModelPath, liveEngineModel);
      }, print);
    },
    timeout: _slow,
    skip:
        liveEngineSkip ??
        (second.isEmpty ? 'set KOBOLD_LIVE_SECOND_MODEL' : null),
  );
  test(
    'a malformed preset keeps the shared model and blocks dispatch',
    () async {
      final s =
          WaifuSession(
              folderRoot: root.path,
              coworker: CharacterCard(name: 'Clover'),
            )
            ..addMember(CharacterCard(name: 'Luna'))
            ..selectMember(1)
            ..configure(1, StudioRole.tester, second);
      final route = WaifuModelRoute(s, provider, storage, () => [second]);
      final broken = await File(p.join(root.path, 'bad.kcpps'))
          .writeAsString('{');
      await storage.presetSettings.setModelPreset(second, broken.path);
      await expectLater(
        route.run(() async {
          fail('A failed load must not dispatch a task.');
        }, print),
        throwsA(isA<KoboldPresetProblem>()),
      );
      expect(
        await liveLoadedModel(port),
        contains(p.basenameWithoutExtension(liveEngineModel)),
      );
    },
    timeout: _slow,
    skip:
        liveEngineSkip ??
        (second.isEmpty ? 'set KOBOLD_LIVE_SECOND_MODEL' : null),
  );
}
