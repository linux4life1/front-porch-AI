// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'grow_model_file.dart';

const String _fixture = 'test/fixtures/gguf_headers/Llama-3.2-3B';

Future<String> writeShortModel(
  Directory dir, {
  required int contextLength,
  String name = 'Old-RP-8k-Q4_K_M.gguf',
}) async {
  final side = jsonDecode(File('$_fixture.json').readAsStringSync()) as Map;
  final header = Uint8List.fromList(File('$_fixture.gguf').readAsBytesSync());
  final key = utf8.encode('llama.context_length');
  final at = _indexOf(header, key);
  if (at < 0) throw StateError('no context length in $_fixture');
  final view = ByteData.sublistView(header);
  if (view.getUint32(at + key.length, Endian.little) != 4) {
    throw StateError('the context length is not a 32-bit number');
  }
  view.setUint32(at + key.length + 4, contextLength, Endian.little);
  final model = p.join(dir.path, name);
  final raf = await File(model).open(mode: FileMode.write);
  await raf.writeFrom(header);
  await raf.close();
  await growModelFile(model, side['fixture_file_bytes'] as int);
  return model;
}

int _indexOf(List<int> bytes, List<int> part) {
  outer:
  for (var i = 0; i + part.length <= bytes.length; i++) {
    for (var j = 0; j < part.length; j++) {
      if (bytes[i + j] != part[j]) continue outer;
    }
    return i;
  }
  return -1;
}
