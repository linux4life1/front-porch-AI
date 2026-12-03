// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/utils/gguf_parser.dart';
import 'package:front_porch_ai/utils/gguf_vision.dart';

List<int> u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();

List<int> i32(int v) => (ByteData(4)..setInt32(0, v, Endian.little)).buffer.asUint8List();

List<int> u64(int v) => (ByteData(8)..setUint64(0, v, Endian.little)).buffer.asUint8List();

List<int> ggufStr(String s) => [...u64(utf8.encode(s).length), ...utf8.encode(s)];

Uint8List ggufHeader(List<(String, int, List<int>)> kv, {int? kvCount}) {
  final b = BytesBuilder()
    ..add(utf8.encode('GGUF'))
    ..add(u32(3))
    ..add(u64(0))
    ..add(u64(kvCount ?? kv.length));
  for (final (key, type, value) in kv) {
    b
      ..add(ggufStr(key))
      ..add(u32(type))
      ..add(value);
  }
  return b.takeBytes();
}

typedef HostileRead = List<Object?>?;

Future<HostileRead> readHostile(String kind, Uint8List bytes) async {
  final dir = await Directory.systemTemp.createTemp('fpai hostile gguf');
  addTearDown(() => dir.delete(recursive: true));
  final file = File(p.join(dir.path, 'hostile.gguf'))..writeAsBytesSync(bytes);
  final port = ReceivePort();
  final isolate = await Isolate.spawn(_entry, [port.sendPort, kind, file.path]);
  try {
    final answer = await port.first.timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw TimeoutException('the $kind reader did not finish: it is stuck on this header'),
    );
    return answer as HostileRead;
  } finally {
    isolate.kill(priority: Isolate.immediate);
    port.close();
  }
}

Future<void> _entry(List<Object> args) async {
  final send = args[0] as SendPort;
  final kind = args[1] as String;
  final path = args[2] as String;
  switch (kind) {
    case 'vision':
      final info = await GgufVisionParser.getVisionInfo(path);
      send.send(info == null ? null : [info.architecture, info.isMultimodal]);
    case 'model':
      final info = await GGUFParser.getModelArchitectureInfo(path);
      send.send(info == null ? null : [info.nLayers, info.kvLayers?.length, info.draftHeads]);
    default:
      throw ArgumentError('unknown reader: $kind');
  }
}
