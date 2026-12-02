// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// What the phone's "Local model" card and chat-preset picker get from the
// server, and what they may set. The model is a real header grown to its
// real size (a sparse file); the presets are real files in the engine
// folder.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/backend_facade.dart';
import 'package:front_porch_ai/utils/utils.dart';

import '../../helpers/grow_model_file.dart';
import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_services.dart';
import '../../golden/support/fakes_storage.dart';

class _Storage extends FakeStorageService {
  _Storage(this._bin);
  final Directory _bin;

  @override
  Directory get binDir => _bin;
}

class _Models extends FakeModelManager {
  @override
  Future<GGUFModelInfo?> getModelArchitectureInfo(String filePath) =>
      GGUFParser.getModelArchitectureInfo(filePath);
}

class _Hardware extends FakeHardwareService {
  _Hardware()
    : super(
        hardwareInfo: HardwareInfo(
          gpuName: 'NVIDIA GeForce GTX 1060 6GB',
          vramMb: 6144,
          ramMb: 16384,
          vendor: 'Nvidia',
          hasCuda: true,
        ),
      );

  FreeMemoryMb? _free = (graphics: 5222, system: 11063);

  @override
  FreeMemoryMb? get freeBeforeEngine => _free;

  @override
  set freeBeforeEngine(FreeMemoryMb? value) => _free = value;
}

class _Kobold extends FakeKoboldService {
  bool running = false;

  @override
  bool get isProcessRunning => running;
}

class _Llm extends FakeLLMProvider {
  final kobold = _Kobold();
  int reloads = 0;

  @override
  KoboldService get koboldService => kobold;

  @override
  Future<KoboldLaunchResult?> reloadChatKobold() async {
    reloads++;
    return null;
  }
}

void main() {
  late Directory dir;
  late _Storage storage;
  late BackendFacade facade;
  late _Llm llm;
  late String preset;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fpai web card');
    const fx = 'test/fixtures/gguf_headers/Qwen3.6-35B-A3B-Q4_K_XL';
    final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;
    final model = p.join(dir.path, 'Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf');
    final raf = await File(model).open(mode: FileMode.write);
    await raf.writeFrom(File('$fx.gguf').readAsBytesSync());
    await raf.close();
    await growModelFile(model, side['fixture_file_bytes'] as int);
    preset = p.join(dir.path, 'Long chats.kcpps');
    File(preset).writeAsStringSync(
      jsonEncode({
        'model_param': model,
        'contextsize': 32768,
        'gpulayers': -1,
        'autofit': true,
        'noswa': true,
      }),
    );
    storage = _Storage(dir);
    await storage.backendSettings.setLastUsedModelPath(model);
    await storage.backendSettings.setContextSize(16384);
    llm = _Llm();
    facade = BackendFacade(llm, storage, _Models(), _Hardware());
  });

  tearDown(() => dir.delete(recursive: true));

  test(
    'auto mode: the plain lines and a verdict for every context size',
    () async {
      final card = await facade.localModel();
      expect(card['modelName'], 'Qwen3.6 35B A3B');
      expect(card['preset'], isNull);
      final auto = card['auto'] as Map;
      expect(
        auto['lines'],
        contains(
          'Set up for this computer automatically. The model is bigger than '
          'your graphics card, so replies come at about reading pace.',
        ),
      );
      expect(auto['context'], 16384);
      expect(auto['largestGood'], 65536);
      final verdicts = auto['verdicts'] as Map;
      // Nothing below 16,384 is offered to the phone (maintainer ruling).
      expect(auto['choices'], [16384, 32768, 65536, 131072, 262144]);
      expect(verdicts.containsKey('8192'), isFalse);
      expect(verdicts['16384']['title'], 'Works like now.');
      expect(verdicts['131072']['outcome'], 'tooBig');
      expect(
        verdicts['131072']['text'],
        contains('The most that works well here is 65,536.'),
      );
      expect((card['presets'] as List).single, {
        'path': preset,
        'name': 'Long chats',
        'line': '32k chat · fitted to the card · smart cache off',
      });
    },
  );

  test('a preset in the engine folder can be chosen, and cleared', () async {
    expect(await facade.setChatPreset(preset), isTrue);
    expect(storage.backendSettings.activeKcppsPath, preset);
    final card = await facade.localModel();
    expect(card['auto'], isNull);
    expect((card['preset'] as Map)['name'], 'Long chats');
    expect(
      (card['preset'] as Map)['words'],
      contains('lets KoboldCpp fit it to your card'),
    );

    expect(await facade.setChatPreset(null), isTrue);
    expect(storage.backendSettings.activeKcppsPath, isNull);
  });

  test('a preset that names its own model makes it the model, so every '
      'screen names what KoboldCpp loads', () async {
    final other = p.join(dir.path, 'Other-7B-Q4_K_M.gguf');
    File(other).writeAsBytesSync([0x47, 0x47, 0x55, 0x46]);
    final owns = p.join(dir.path, 'Owns a model.kcpps');
    File(owns).writeAsStringSync(
      jsonEncode({'model_param': other, 'contextsize': 8192, 'noswa': true}),
    );
    expect(await facade.setChatPreset(owns), isTrue);
    expect(storage.backendSettings.lastUsedModelPath, other);
    expect(storage.presetSettings.modelPresetMap[other], owns);
    final card = await facade.localModel();
    expect(card['modelName'], 'Other 7B');
  });

  test('no other path is taken: the server may be reachable from the '
      'internet', () async {
    final outside = File(p.join(Directory.systemTemp.path, 'x.kcpps'))
      ..writeAsStringSync('{}');
    addTearDown(outside.deleteSync);
    expect(await facade.setChatPreset(outside.path), isFalse);
    expect(await facade.setChatPreset('/etc/passwd'), isFalse);
    expect(storage.backendSettings.activeKcppsPath, isNull);
  });

  test('the context is set within its range only', () async {
    expect(await facade.setLocalContext(32768), isTrue);
    expect(storage.backendSettings.contextSize, 32768);
    expect(await facade.setLocalContext(100), isFalse);
    expect(await facade.setLocalContext(5000000), isFalse);
    expect(storage.backendSettings.contextSize, 32768);
  });

  test('a context tapped just before a preset pick does not reload again '
      'after it', () async {
    llm.kobold.running = true;
    expect(await facade.setLocalContext(32768), isTrue);
    expect(await facade.setChatPreset(preset), isTrue);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(llm.reloads, 1);
  });

  test("while a preset is in use the context is the preset's, as on the "
      'desktop', () async {
    // In use: KoboldCpp is the backend (the fake storage starts on a remote
    // one, where a chosen preset is not read and the context is the user's).
    await storage.backendSettings.setBackendType('kobold');
    expect(await facade.setChatPreset(preset), isTrue);
    final before = storage.backendSettings.contextSize;
    expect(await facade.setLocalContext(65536), isFalse);
    expect(storage.backendSettings.contextSize, before);
  });
}
