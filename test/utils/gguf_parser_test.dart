// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Changed 2026-10-05: GGUFParser.getKvCacheBytesPerToken is gone. It was a
// two-line door to getModelArchitectureInfo(...).kvBytesPerToken kept for the
// old memory bar in Settings → Advanced → Hardware & GPU, which was retired.
// Every case reads the same figure through [_kvBytesPerToken], which is that
// one line; no file, input or expected number changed.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/utils/gguf_parser.dart';

Uint8List _buildGgufV3(Map<String, dynamic> kvPairs) {
  final builder = BytesBuilder();

  builder.add(utf8.encode('GGUF'));

  builder.add(_uint32(3));

  builder.add(_uint64(0));

  builder.add(_uint64(kvPairs.length.toInt()));

  for (final entry in kvPairs.entries) {
    final keyBytes = utf8.encode(entry.key);
    builder.add(_uint64(keyBytes.length));
    builder.add(keyBytes);

    builder.add(_uint32(8));

    final valueBytes = utf8.encode(entry.value.toString());
    builder.add(_uint64(valueBytes.length));
    builder.add(valueBytes);
  }

  return Uint8List.fromList(builder.takeBytes());
}

Uint8List _uint32(int value) {
  return Uint8List(4)..buffer.asUint32List()[0] = value;
}

Uint8List _uint64(int value) {
  return Uint8List(8)..buffer.asUint64List()[0] = value;
}

Future<int?> _kvBytesPerToken(String path) async => (await GGUFParser.getModelArchitectureInfo(path))?.kvBytesPerToken;

void main() {
  group('GGUFParser', () {
    test(
      'returns null for a missing file, a header it cannot read or a model with no heads', () async {
        expect(await _kvBytesPerToken('/nonexistent/path/model.gguf'), isNull);

        final empty = File('${Directory.systemTemp.path}/gguf_empty_test.gguf');
        await empty.writeAsBytes([]);
        expect(await _kvBytesPerToken(empty.path), isNull);
        if (await empty.exists()) await empty.delete();

        final noMagic = File(
          '${Directory.systemTemp.path}/gguf_nomagic_test.gguf',
        );
        await noMagic.writeAsBytes(utf8.encode('not a gguf file'));
        expect(await _kvBytesPerToken(noMagic.path), isNull);
        if (await noMagic.exists()) await noMagic.delete();

        final shortHeader = File(
          '${Directory.systemTemp.path}/gguf_truncated_test.gguf',
        );
        await shortHeader.writeAsBytes(Uint8List(2));
        expect(await _kvBytesPerToken(shortHeader.path), isNull);
        if (await shortHeader.exists()) await shortHeader.delete();

        final zeroHeads = _buildGgufV3({
          'general.architecture': 'llama', 'llama.block_count': '32', 'llama.attention.head_count': '0', 'llama.attention.head_count_kv': '8', 'llama.embedding_length': '4096',
        });
        final zeroHeadsFile = File(
          '${Directory.systemTemp.path}/gguf_zero_heads_test.gguf',
        );
        await zeroHeadsFile.writeAsBytes(zeroHeads);
        expect(await _kvBytesPerToken(zeroHeadsFile.path), isNull);
        if (await zeroHeadsFile.exists()) await zeroHeadsFile.delete();

        // No general.architecture key: the arch-prefixed counts are all absent.
        final loneArch = _buildGgufV3({'general.architecture': 'llama'});
        final truncated = Uint8List(loneArch.length ~/ 2);
        truncated.setRange(0, loneArch.length ~/ 2, loneArch);
        final truncatedKvFile = File(
          '${Directory.systemTemp.path}/gguf_trunc_kv_test.gguf',
        );
        await truncatedKvFile.writeAsBytes(truncated);
        expect(await _kvBytesPerToken(truncatedKvFile.path), isNull);
        if (await truncatedKvFile.exists()) await truncatedKvFile.delete();

        final builder = BytesBuilder();
        builder.add(utf8.encode('GGUF'));
        builder.add(_uint32(3));
        builder.add(_uint64(0)); // KV count = 0
        builder.add(_uint64(0)); // Tensor count = 0
        final zeroKvFile = File(
          '${Directory.systemTemp.path}/gguf_zero_kv_test.gguf',
        );
        await zeroKvFile.writeAsBytes(Uint8List.fromList(builder.takeBytes()));
        expect(await _kvBytesPerToken(zeroKvFile.path), isNull);
        if (await zeroKvFile.exists()) await zeroKvFile.delete();
      },
    );

    test(
      'computes kvBytesPerToken for each architecture and for the missing keys', () async {
        final llama = _buildGgufV3({
          'general.architecture': 'llama', 'llama.block_count': '32', 'llama.attention.head_count': '32', 'llama.attention.head_count_kv': '8', 'llama.embedding_length': '4096',
        });
        final llamaFile = File(
          '${Directory.systemTemp.path}/gguf_llama_test.gguf',
        );
        await llamaFile.writeAsBytes(llama);
        expect(await _kvBytesPerToken(llamaFile.path), equals(131072));
        if (await llamaFile.exists()) await llamaFile.delete();

        final mistral = _buildGgufV3({
          'general.architecture': 'mistral', 'mistral.block_count': '32', 'mistral.attention.head_count': '32', 'mistral.attention.head_count_kv': '8', 'mistral.embedding_length': '4096',
        });
        final mistralFile = File(
          '${Directory.systemTemp.path}/gguf_mistral_test.gguf',
        );
        await mistralFile.writeAsBytes(mistral);
        expect(await _kvBytesPerToken(mistralFile.path), equals(131072));
        if (await mistralFile.exists()) await mistralFile.delete();

        final qwen = _buildGgufV3({
          'general.architecture': 'qwen2', 'qwen2.block_count': '24', 'qwen2.attention.head_count': '24', 'qwen2.attention.head_count_kv': '8', 'qwen2.embedding_length': '2048',
        });
        final qwenFile = File(
          '${Directory.systemTemp.path}/gguf_qwen_test.gguf',
        );
        await qwenFile.writeAsBytes(qwen);
        final qwenResult = await _kvBytesPerToken(qwenFile.path);
        expect(qwenResult, isNotNull);
        expect(qwenResult!, greaterThan(0));
        if (await qwenFile.exists()) await qwenFile.delete();

        // No general.architecture key: the llama defaults apply.
        final noArch = _buildGgufV3({
          'llama.block_count': '32', 'llama.attention.head_count': '32', 'llama.embedding_length': '4096',
        });
        final noArchFile = File(
          '${Directory.systemTemp.path}/gguf_noarch_test.gguf',
        );
        await noArchFile.writeAsBytes(noArch);
        expect(await _kvBytesPerToken(noArchFile.path), equals(524288));
        if (await noArchFile.exists()) await noArchFile.delete();

        // No head_count_kv key: it defaults to head_count.
        final noKvHeads = _buildGgufV3({
          'general.architecture': 'llama', 'llama.block_count': '32', 'llama.attention.head_count': '32', 'llama.embedding_length': '4096',
        });
        final noKvHeadsFile = File(
          '${Directory.systemTemp.path}/gguf_no_kvheads_test.gguf',
        );
        await noKvHeadsFile.writeAsBytes(noKvHeads);
        expect(await _kvBytesPerToken(noKvHeadsFile.path), equals(524288));
        if (await noKvHeadsFile.exists()) await noKvHeadsFile.delete();

        final large = _buildGgufV3({
          'general.architecture': 'llama', 'llama.block_count': '96', 'llama.attention.head_count': '96', 'llama.attention.head_count_kv': '8', 'llama.embedding_length': '12288',
        });
        final largeFile = File(
          '${Directory.systemTemp.path}/gguf_large_test.gguf',
        );
        await largeFile.writeAsBytes(large);
        expect(await _kvBytesPerToken(largeFile.path), equals(393216));
        if (await largeFile.exists()) await largeFile.delete();
      },
    );
  });
}
