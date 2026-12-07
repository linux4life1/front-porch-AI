// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/utils/utils.dart';

const _dir = 'test/fixtures/gguf_headers';
const _free = 16332;

({GGUFModelInfo info, int bytes}) _model(String name) {
  final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final header = GGUFFileReader.parseHeaderBytes(File('$_dir/$name.gguf').readAsBytesSync())!;
  final bytes = side['fixture_file_bytes'] as int;
  return (info: GGUFParser.modelInfoFromHeader(header, fileSize: bytes)!, bytes: bytes);
}

KoboldLoad _load(String name, {required int context, int? layers, int moeCpu = 0}) {
  final m = _model(name);
  return koboldLoad(
    info: m.info,
    fileSizeBytes: m.bytes,
    contextSize: context,
    batchSize: 512,
    cacheSizeFactor: 1.0,
    slidingWindowOn: false,
    flashAttention: true,
    backend: KoboldMemoryBackend.vulkan,
    gpuLayers: layers,
    moeCpuBlocks: moeCpu,
  );
}

KoboldLoad _fit(String name, {required int context, required int padding, double cache = 1.0}) {
  final m = _model(name);
  return koboldMostThatFits(
    info: m.info,
    fileSizeBytes: m.bytes,
    contextSize: context,
    batchSize: 512,
    cacheSizeFactor: cache,
    slidingWindowOn: false,
    flashAttention: true,
    backend: KoboldMemoryBackend.vulkan,
    budgetMb: _free - padding,
  );
}

void main() {
  group('a layer count puts the output and the LAST blocks on the card', () {
    test('Qwen3-14B, 20 of 41 layers at 64k', () {
      final l = _load('Qwen3-14B', context: 65536, layers: 20);
      expect(l.modelMb, 4843.57.ceil());
      expect(l.expertsMb, 0);
      expect(l.cacheMb, 4883);
      expect(l.ramCacheMb, 5397);
      expect(l.ramWeightsMb, closeTo(5178, 1));
    });

    test('with blocks in system memory the working buffer grows, and the '
        'estimate stays at or just above it', () {
      final split = _load('Qwen3-14B', context: 65536, layers: 20);
      expect(split.computeMb, greaterThanOrEqualTo(480));
      expect(split.computeMb, lessThanOrEqualTo((479.75 * 1.05).ceil()));
      final whole = _load('Qwen3-14B', context: 16384);
      expect(whole.computeMb, lessThan(split.computeMb));
    });
  });

  test('moecpu keeps the experts of the first blocks in system memory', () {
    final all = _load('Qwen3-30B-A3B', context: 16384, moeCpu: 999);
    expect(all.modelMb, 784.42.ceil());
    expect(all.expertsMb, 0);
    expect(all.expertBlocksOnCard, 0);
    expect(all.cacheMb, 1560);

    final some = _load('Qwen3-30B-A3B', context: 16384, moeCpu: 40);
    expect(some.expertBlocksOnCard, 8);
    expect(some.modelMb, all.modelMb);
    expect(some.modelMb + some.expertsMb, (784.42 + 324.0 + 7 * 373.5).ceil());
    expect(some.ramWeightsMb, lessThan(all.ramWeightsMb));
  });

  group('the most that fits is what KoboldCpp\'s own fit chose', () {
    test('Qwen3-14B at 64k: 30 of 41 layers, at 32k: all of them', () {
      final at64k = _fit('Qwen3-14B', context: 65536, padding: 1024);
      expect(at64k.gpuLayers, 30);
      expect(at64k.modelMb, 7045.45.ceil());
      expect(at64k.cacheMb, 7453);
      expect(_fit('Qwen3-14B', context: 32768, padding: 1024).allOnCard, true);
    });

    test('Qwen3-30B-A3B: every layer on the card, and as many experts as '
        'fit, never more than the engine placed', () {
      void check(KoboldLoad l, double engine) {
        expect(l.gpuLayers, l.layerCount);
        final onCard = l.modelMb + l.expertsMb;
        expect(onCard, lessThanOrEqualTo(engine.ceil()));
        expect(onCard, greaterThan(engine - 373.5));
      }

      check(_fit('Qwen3-30B-A3B', context: 16384, padding: 1024), 13347.42);
      check(_fit('Qwen3-30B-A3B', context: 32768, padding: 1024, cache: 0.53125), 13347.42);
      check(_fit('Qwen3-30B-A3B', context: 16384, padding: 32), 14368.92);
    });
  });
}
