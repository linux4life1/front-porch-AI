// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/services.dart';

import '../../helpers/grow_model_file.dart';
import 'loopback_kobold.dart' show ProcesslessKobold;

typedef SpeedsOf = ({double read, double write}) Function(Map<String, dynamic> loaded);

class SpeedEngine {
  SpeedEngine._(this._server, this.adminDir, this.speedsOf);

  static Future<SpeedEngine> start(String adminDir, SpeedsOf speedsOf) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return SpeedEngine._(server, adminDir, speedsOf).._serve();
  }

  final HttpServer _server;
  final String adminDir;
  final SpeedsOf speedsOf;
  String get baseUrl => 'http://127.0.0.1:${_server.port}';
  Future<void> close() => _server.close(force: true);

  void Function(String output)? printed;

  Future<void> Function(int timing)? beforeTiming;

  bool Function(String name)? refuseReload;

  final reloads = <String>[];

  Map<String, dynamic> loaded = {};
  int timings = 0;
  DateTime _started = DateTime.now();

  String get _model => 'koboldcpp/${p.basenameWithoutExtension(loaded['model_param']?.toString() ?? 'none')}';

  void _serve() => _server.listen((r) async {
    final body = await utf8.decodeStream(r);
    final Object? answer = switch (r.uri.path) {
      '/api/admin/reload_config' => _reload(body),
      '/api/extra/perf' => {'uptime': DateTime.now().difference(_started).inMilliseconds / 1000, 'idle': 1, 'queue': 0},
      '/api/v1/model' => {'result': _model},
      '/api/extra/true_max_context_length' => {'value': loaded['contextsize'] ?? 16384},
      '/api/extra/version' => {'result': 'KoboldCpp', 'version': '1.122.1'},
      '/v1/chat/completions' => {
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'Ready.'},
            'finish_reason': 'length',
          },
        ],
        'usage': {'completion_tokens': 2},
      },
      '/api/v1/generate' => await _generate(body),
      _ => null,
    };
    r.response
      ..statusCode = answer == null ? 404 : 200
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer ?? {'error': 'not found'}));
    await r.response.close();
  });

  Map<String, dynamic> _reload(String body) {
    final name = (jsonDecode(body) as Map)['filename'] as String;
    reloads.add(name);
    if (refuseReload?.call(name) ?? false) return {'success': false};
    Timer(const Duration(milliseconds: 500), () {
      _started = DateTime.now();
      loaded = (jsonDecode(File(p.join(adminDir, name)).readAsStringSync()) as Map).cast<String, dynamic>();
    });
    return {'success': true};
  }

  Future<Map<String, dynamic>> _generate(String body) async {
    final json = jsonDecode(body) as Map;
    final words = json['prompt'].toString().trim().split(RegExp(r'\s+'));
    final wrote = (json['max_length'] as num).toInt();
    final n = ++timings;
    await beforeTiming?.call(n);
    final s = speedsOf(loaded);
    String secs(double v) => v.toStringAsFixed(2);
    printed?.call(
      '\n[10:49:15] CtxLimit:${words.length + wrote}/16384, Init:0.01s, '
      'Processed:${words.length} in ${secs(words.length / s.read)}s '
      '(${s.read.toStringAsFixed(2)}T/s), '
      'Generated:$wrote/$wrote in ${secs(wrote / s.write)}s '
      '(${s.write.toStringAsFixed(2)}T/s), Total:9.99s',
    );
    return {
      'results': [
        {'text': 'And then the rain came.'},
      ],
    };
  }
}

class _EngineFile extends BackendManager {
  _EngineFile(super.storage, this.exe);
  final String exe;

  @override
  String? get backendPath => exe;
}

class SpeedTestRig {
  SpeedTestRig._(this.root, this.storage, this.engine, this.kobold, this.llm);

  static const card = 'NVIDIA GeForce RTX 4090';

  static Future<SpeedTestRig> start(Directory root, SpeedsOf speedsOf) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => call.method == 'getApplicationDocumentsDirectory' ? root.path : null,
    );
    SharedPreferences.setMockInitialValues({'character_evolution_enabled': false});
    final storage = StorageService();
    await storage.initialized;
    final b = storage.backendSettings;
    await b.setBackendType('kobold');
    await storage.binDir.create(recursive: true);
    final adminDir = koboldAdminDirFor(storage);
    await Directory(adminDir).create(recursive: true);
    final exe = File(p.join(storage.binDir.path, 'koboldcpp'))..writeAsBytesSync(List.filled(64, 1));
    await KoboldBinaryVersion.write(storage.binDir.path, version: '1.122.1', size: 64);
    await b.setLastUsedModelPath(await modelFile(root, 'Qwen3-14B'));
    final engine = await SpeedEngine.start(adminDir, speedsOf);
    final kobold = ProcesslessKobold(storage)
      ..setBaseUrl(engine.baseUrl)
      ..hardwareInfo = (() => HardwareInfo(gpuName: card, vramMb: 24564, ramMb: 65536, vendor: 'Nvidia', hasCuda: true))
      ..freeBeforeLaunch = (graphics: 23000, system: 60000);
    engine.printed = kobold.debugEngineSaid;
    final llm = LLMProvider(
      kobold,
      OpenRouterService(apiUrl: '', apiKey: '', modelName: ''),
      storage,
      _EngineFile(storage, exe.path),
    );
    kobold.debugMarkProcessRunning();
    await kobold.debugMarkModelReady();
    await llm.reloadChatKobold();
    engine.reloads.clear();
    return SpeedTestRig._(root, storage, engine, kobold, llm);
  }

  final Directory root;
  final StorageService storage;
  final SpeedEngine engine;
  final ProcesslessKobold kobold;
  final LLMProvider llm;

  KoboldSpeedTest get test => llm.koboldSpeedTest!;
  String get model => storage.backendSettings.lastUsedModelPath!;

  Future<void> finished() async {
    final end = DateTime.now().add(const Duration(minutes: 2));
    while (test.running) {
      if (DateTime.now().isAfter(end)) fail('the speed test never ended');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> close() async {
    llm.dispose();
    await engine.close();
  }

  static Future<String> modelFile(Directory dir, String fixture, {String? name}) async {
    const fx = 'test/fixtures/gguf_headers';
    final side = jsonDecode(File('$fx/$fixture.json').readAsStringSync()) as Map;
    final file = File(p.join(dir.path, '${name ?? fixture}.gguf'));
    final raf = await file.open(mode: FileMode.write);
    await raf.writeFrom(File('$fx/$fixture.gguf').readAsBytesSync());
    await raf.close();
    await growModelFile(file.path, side['fixture_file_bytes'] as int);
    return file.path;
  }
}
