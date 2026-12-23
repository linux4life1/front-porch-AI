// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:path/path.dart' as p;

import '../helpers/gguf_vocab_file.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fpai_model_identity_');
    clearModelFingerprintCache();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> writeGguf({
    String name = 'demo-Q6_K.gguf',
    int padBytes = 0,
  }) async {
    final path = p.join(dir.path, name);
    final header = ggufWithVocab(tokens: const ['a', 'b'], template: 'chat');
    final bytes = BytesBuilder()..add(header);
    if (padBytes > 0) bytes.add(Uint8List(padBytes));
    await File(path).writeAsBytes(bytes.toBytes());
    return path;
  }

  test(
    'Hugging Face SHA256 sidecar is stored and preferred over a fingerprint',
    () async {
      final path = await writeGguf();
      const sha =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      await saveHuggingFaceSha256(path, sha);
      expect(await readHuggingFaceSha256(path), sha);

      final hash = await resolveModelHash(path);
      expect(hash, isNotNull);
      expect(hash!.kind, ModelHashKind.sha256);
      expect(hash.value, sha);
      expect(hash.label, 'SHA256');
    },
  );

  test('local GGUF without a sidecar gets a Header Fingerprint, not a SHA256 label', () async {
    final path = await writeGguf(padBytes: 4096);
    final hash = await resolveModelHash(path);
    expect(hash, isNotNull);
    expect(hash!.kind, ModelHashKind.headerFingerprint);
    expect(hash.label, 'Header Fingerprint');
    expect(hash.value, hasLength(64));
    expect(await readHuggingFaceSha256(path), isNull);
  });

  test('fingerprint cache keys on path, size, and mtime and stays cheap on a padded file', () async {
    final path = await writeGguf(padBytes: 2 * 1024 * 1024);
    final first = await fingerprintGgufHeader(path);
    final second = await fingerprintGgufHeader(path);
    expect(first, isNotNull);
    expect(second, first);

    await File(path).writeAsBytes([...await File(path).readAsBytes(), 1, 2, 3]);
    final third = await fingerprintGgufHeader(path);
    expect(third, isNot(first));
  });

  test('missing or remote-style paths omit the hash cleanly', () async {
    expect(await resolveModelHash(null), isNull);
    expect(await resolveModelHash(''), isNull);
    expect(await resolveModelHash(p.join(dir.path, 'no-such.gguf')), isNull);

    final notGguf = p.join(dir.path, 'notes.txt');
    await File(notGguf).writeAsString('hello');
    expect(await fingerprintGgufHeader(notGguf), isNull);
    expect(await resolveModelHash(notGguf), isNull);
  });

  test('invalid sidecar contents are ignored', () async {
    final path = await writeGguf();
    await File(modelShaSidecarPath(path)).writeAsString('not-a-hash\n');
    expect(await readHuggingFaceSha256(path), isNull);
    final hash = await resolveModelHash(path);
    expect(hash!.kind, ModelHashKind.headerFingerprint);
  });

  test(
    'sidecar size or mtime mismatch falls back to the header fingerprint',
    () async {
      final path = await writeGguf();
      const sha =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      await saveHuggingFaceSha256(path, sha);
      expect(await readHuggingFaceSha256(path), sha);

      await File(path)
          .writeAsBytes([...await File(path).readAsBytes(), 1, 2, 3]);
      expect(await readHuggingFaceSha256(path), isNull);
      final hash = await resolveModelHash(path);
      expect(hash, isNotNull);
      expect(hash!.kind, ModelHashKind.headerFingerprint);
      expect(hash.value, isNot(sha));
    },
  );

  test('missing model file ignores a leftover sidecar', () async {
    final path = await writeGguf();
    const sha =
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    await saveHuggingFaceSha256(path, sha);
    await File(path).delete();
    expect(await readHuggingFaceSha256(path), isNull);
    expect(await resolveModelHash(path), isNull);
  });

  test('oversized or non-regular sidecars are ignored', () async {
    final path = await writeGguf();
    await File(modelShaSidecarPath(path)).writeAsString('x' * 200);
    expect(await readHuggingFaceSha256(path), isNull);

    await File(modelShaSidecarPath(path)).delete();
    final fifo = await Process.run('mkfifo', [modelShaSidecarPath(path)]);
    expect(fifo.exitCode, 0, reason: fifo.stderr.toString());
    expect(await readHuggingFaceSha256(path), isNull);
    final hash = await resolveModelHash(path);
    expect(hash!.kind, ModelHashKind.headerFingerprint);
  });
}
