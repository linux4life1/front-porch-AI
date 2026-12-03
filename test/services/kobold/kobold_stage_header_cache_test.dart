// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/hardware_info.dart';
import 'package:front_porch_ai/services/kobold_launch_args.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import '../kobold_service_test.dart' show createStorageService, setupPathProviderMock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  late StorageService storage;
  late Directory dir;

  setUp(() async {
    storage = await createStorageService();
    dir = Directory.systemTemp.createTempSync('fpai header cache');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  void write(File file, int size, List<int> header) {
    final raf = file.openSync(mode: FileMode.write);
    raf.writeFromSync(header);
    raf.setPositionSync(size - 1);
    raf.writeByteSync(0);
    raf.closeSync();
  }

  Future<Map<String, dynamic>> stage(String model) async {
    final staged = await stageKoboldRole(
      storage: storage,
      executablePath: p.join(dir.path, 'koboldcpp'),
      name: 'fpai-worker.kcpps',
      modelPath: model,
      kcppsPath: null,
      mmprojPath: null,
      gpuLayers: 0,
      contextSize: 16384,
      useVulkan: false,
      useCublas: true,
      useMetal: false,
      useRocm: false,
      hardware: HardwareInfo(
        gpuName: 'NVIDIA GeForce RTX 4080',
        vramMb: 16384,
        ramMb: 32768,
        vendor: 'Nvidia',
        hasCuda: true,
      ),
      free: (graphics: 16000, system: 28000),
    );
    return jsonDecode(staged.key) as Map<String, dynamic>;
  }

  test('the same file is not read again; a file that changed is', () async {
    const fx = 'test/fixtures/gguf_headers/Qwen3-14B';
    final size = (jsonDecode(File('$fx.json').readAsStringSync()) as Map)['fixture_file_bytes'] as int;
    final file = File(p.join(dir.path, 'Qwen3-14B.gguf'));
    write(file, size, File('$fx.gguf').readAsBytesSync());
    final long = DateTime.utc(2026, 1, 1);
    file.setLastModifiedSync(long);

    expect((await stage(file.path))['batchsize'], 1024);

    file.deleteSync();
    write(file, size, const []);
    file.setLastModifiedSync(long);
    expect((await stage(file.path))['batchsize'], 1024);

    file.setLastModifiedSync(DateTime.utc(2026, 1, 2));
    expect((await stage(file.path))['batchsize'], 512);
  });
}
