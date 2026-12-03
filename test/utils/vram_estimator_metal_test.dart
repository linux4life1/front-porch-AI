// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/utils/utils.dart';

const _dir = 'test/fixtures/gguf_headers';

final _infos = <String, ({GGUFModelInfo info, int bytes})>{};

({GGUFModelInfo info, int bytes}) _model(String name) => _infos.putIfAbsent(name, () {
  final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final bytes = side['fixture_file_bytes'] as int;
  final header = GGUFFileReader.parseHeaderBytes(File('$_dir/$name.gguf').readAsBytesSync())!;
  return (info: GGUFParser.modelInfoFromHeader(header, fileSize: bytes)!, bytes: bytes);
});

void main() {
  final loads =
      (jsonDecode(File('test/fixtures/kobold_loads/metal-1.122.1.json').readAsStringSync()) as Map)['loads'] as List;

  for (final load in loads.cast<Map<String, dynamic>>()) {
    final model = load['model'] as String;
    final context = load['context'] as int;
    final batch = load['batch'] as int;
    final cache = load['cache'] as String;
    final swa = load['sliding_window'] as bool;
    final fa = load['flash_attention'] as bool;
    final kv = (load['kv_mib'] as num).toDouble();
    final compute = (load['compute_mib'] as num).toDouble();

    test('$model, ${context ~/ 1024}k, batch $batch, $cache'
        '${swa ? ', sliding window on' : ''}'
        '${fa ? '' : ', flash attention off'}', () {
      final m = _model(model);
      final e = koboldLoad(
        info: m.info,
        fileSizeBytes: m.bytes,
        contextSize: context,
        batchSize: batch,
        cacheSizeFactor: KvQuant.parse(cache).sizeFactor,
        slidingWindowOn: swa,
        flashAttention: fa,
        backend: KoboldMemoryBackend.metal,
      );
      expect(e.cacheMb, kv.ceil(), reason: 'the cache');
      expect(
        e.computeMb,
        allOf(greaterThanOrEqualTo(compute.ceil()), lessThanOrEqualTo((compute * 1.20).ceil())),
        reason: 'the working memory',
      );
    });
  }
}
