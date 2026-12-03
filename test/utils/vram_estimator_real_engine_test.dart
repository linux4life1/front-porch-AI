// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/utils/utils.dart';

const _dir = 'test/fixtures/gguf_headers';

({GGUFModelInfo info, int fileBytes}) _model(String name) {
  final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final header = GGUFFileReader.parseHeaderBytes(File('$_dir/$name.gguf').readAsBytesSync())!;
  final fileBytes = side['fixture_file_bytes'] as int;
  return (info: GGUFParser.modelInfoFromHeader(header, fileSize: fileBytes)!, fileBytes: fileBytes);
}

KoboldLoad _estimate(
  String name, {
  required int context,
  int batch = 512,
  String quant = 'f16',
  bool slidingWindowOn = false,
  bool expertsInSystemMemory = true,
  KoboldMemoryBackend backend = KoboldMemoryBackend.vulkan,
  bool flashAttention = true,
}) {
  final m = _model(name);
  return koboldLoad(
    info: m.info,
    fileSizeBytes: m.fileBytes,
    contextSize: context,
    batchSize: batch,
    cacheSizeFactor: KvQuant.parse(quant).sizeFactor,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    backend: backend,
    moeCpuBlocks: m.info.isMoe && expertsInSystemMemory ? m.info.nLayers : 0,
  );
}

extension _OnCard on KoboldLoad {
  int get weightsMb => modelMb + expertsMb;
}

Matcher _exactly(double engineMiB) => equals(engineMiB.ceil());

Matcher _atLeastButClose(double engineMiB) =>
    allOf(greaterThanOrEqualTo(engineMiB.ceil()), lessThanOrEqualTo((engineMiB * 1.10).ceil()));

void main() {
  group('a dense model (Qwen3-14B Q5_K_M) on a 16 GB card', () {
    test('the weights on the card are what the engine put there', () {
      expect(_estimate('Qwen3-14B', context: 16384).weightsMb, _exactly(9511.75));
    });

    test('the attention cache matches at every context size and cache '
        'type that was loaded', () {
      expect(_estimate('Qwen3-14B', context: 16384).cacheMb, _exactly(2600));
      expect(_estimate('Qwen3-14B', context: 32768).cacheMb, _exactly(5160));
      expect(_estimate('Qwen3-14B', context: 40960).cacheMb, _exactly(6440));
      expect(_estimate('Qwen3-14B', context: 65536, quant: 'q8_0').cacheMb, _exactly(5461.25));
      expect(_estimate('Qwen3-14B', context: 65536, quant: 'q4_0').cacheMb, _exactly(2891.25));
    });

    test('the compute buffer is never below what the engine reserved', () {
      expect(_estimate('Qwen3-14B', context: 16384).computeMb, _atLeastButClose(316.75));
    });
  });

  group('a MoE model (Qwen3-30B-A3B Q4_K_M) on a 16 GB card', () {
    test('with the experts in system memory, the weights on the card are '
        'what the engine put there', () {
      expect(_estimate('Qwen3-30B-A3B', context: 16384).weightsMb, _exactly(784.42));
    });

    test('the attention cache matches', () {
      expect(_estimate('Qwen3-30B-A3B', context: 16384).cacheMb, _exactly(1560));
      expect(_estimate('Qwen3-30B-A3B', context: 32768, quant: 'q8_0').cacheMb, _exactly(1644.75));
      expect(_estimate('Qwen3-30B-A3B', context: 65536, quant: 'q4_0').cacheMb, _exactly(1734.75));
    });

    test('the compute buffer is never below what the engine reserved', () {
      expect(_estimate('Qwen3-30B-A3B', context: 16384).computeMb, _atLeastButClose(300.75));
    });
  });

  group('a hybrid MoE model (Qwen3.6-35B-A3B Q4_K_XL) on a 6 GB card', () {
    test('the weights that always sit on the card', () {
      expect(_estimate('Qwen3.6-35B-A3B-Q4_K_XL', context: 16384).weightsMb, _exactly(2038.80));
    });

    test('only one layer in four keeps a cache, and the recurrent layers '
        'keep a small fixed state beside it', () {
      final info = _model('Qwen3.6-35B-A3B-Q4_K_XL').info;
      expect(info.kvLayers, hasLength(10));
      expect(info.recurrentStateBytes / (1024 * 1024), closeTo(62.81, 0.01));
      expect(_estimate('Qwen3.6-35B-A3B-Q4_K_XL', context: 16384).cacheMb, 325 + 63);
    });

    test('it has no sliding window, so that setting changes nothing', () {
      final info = _model('Qwen3.6-35B-A3B-Q4_K_XL').info;
      expect(info.hasSlidingWindow, isFalse);
      expect(
        _estimate('Qwen3.6-35B-A3B-Q4_K_XL', context: 16384, slidingWindowOn: true).cacheMb,
        _estimate('Qwen3.6-35B-A3B-Q4_K_XL', context: 16384).cacheMb,
      );
    });

    test('the compute buffer is never below what the engine reserved', () {
      expect(
        _estimate('Qwen3.6-35B-A3B-Q4_K_XL', context: 16384, batch: 1024, backend: KoboldMemoryBackend.cuda).computeMb,
        _atLeastButClose(1053.07),
      );
    });
  });

  group('working memory at larger batches, Vulkan', () {
    test('below 1 GiB of output scores it is the output part', () {
      expect(_estimate('Qwen3-14B', context: 16384, batch: 1536).computeMb, _atLeastButClose(950.25));
    });

    test('from 1 GiB of output scores the output and the layers add up', () {
      expect(_estimate('Qwen3-14B', context: 16384, batch: 2048).computeMb, _atLeastButClose(1740.05));
      expect(_estimate('Qwen3-30B-A3B', context: 16384, batch: 2048).computeMb, _atLeastButClose(1697.54));
    });
  });

  group('flash attention off (the ROCm build, as the app launches it)', () {
    test('the working memory holds a layer\'s attention scores', () {
      expect(
        _estimate('Qwen3-14B', context: 16384, backend: KoboldMemoryBackend.rocm, flashAttention: false).computeMb,
        _atLeastButClose(1376.51),
      );
      expect(
        _estimate('Qwen3-30B-A3B', context: 16384, backend: KoboldMemoryBackend.rocm, flashAttention: false).computeMb,
        _atLeastButClose(1098.51),
      );
    });
  });

  group('Gemma 4 12B Q4_K_M (sliding window, tied output) on a 16 GB card', () {
    const gemma = 'gemma-4-12b-it';

    test('the card holds the blocks and a second copy of the embedding', () {
      expect(_estimate(gemma, context: 16384).weightsMb, _exactly(6776.84));
    });

    test('sliding window off: every layer holds the whole context', () {
      expect(_estimate(gemma, context: 16384).cacheMb, _exactly(5460));
      expect(_estimate(gemma, context: 32768, quant: 'q8_0').cacheMb, _exactly(5756.62));
    });

    test('sliding window on: the sliding layers hold the window and one '
        'batch', () {
      expect(_estimate(gemma, context: 16384, slidingWindowOn: true).cacheMb, _exactly(780));
      expect(_estimate(gemma, context: 16384, batch: 1024, slidingWindowOn: true).cacheMb, _exactly(940));
      expect(_estimate(gemma, context: 32768, slidingWindowOn: true).cacheMb, _exactly(1036));
    });

    test('flash attention off sizes every layer\'s values to the largest', () {
      expect(_estimate(gemma, context: 16384, flashAttention: false).cacheMb, _exactly(5850));
    });

    test('the working memory is never below what the engine reserved', () {
      expect(_estimate(gemma, context: 16384).computeMb, _atLeastButClose(527.00));
      expect(_estimate(gemma, context: 16384, batch: 1024).computeMb, _atLeastButClose(1331.04));
      expect(_estimate(gemma, context: 16384, batch: 2048).computeMb, _atLeastButClose(2662.08));
      expect(_estimate(gemma, context: 16384, batch: 1024, slidingWindowOn: true).computeMb, _atLeastButClose(1302.79));
      expect(_estimate(gemma, context: 16384, batch: 1536, slidingWindowOn: true).computeMb, _atLeastButClose(1955.68));
      expect(
        _estimate(gemma, context: 16384, backend: KoboldMemoryBackend.rocm, flashAttention: false).computeMb,
        _atLeastButClose(648.01),
      );
    });
  });
}
