// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Hugging Face SHA256 sidecars must leave with the model they describe.
// Deleting or replacing a GGUF cannot leave the old hash behind.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/download_manager.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:front_porch_ai/services/model_manager.dart';
import 'package:front_porch_ai/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late StorageService storage;
  late DownloadManager downloads;
  late ModelManager models;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fpai_sha_sidecar_');
    storage = StorageService.sandbox(root.path);
    downloads = DownloadManager(targetDir: storage.modelsDir.path);
    models = ModelManager(storage, downloads);
    await storage.modelsDir.create(recursive: true);
  });

  tearDown(() async {
    models.dispose();
    downloads.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<String> writeModel(String name, List<int> bytes) async {
    final path = p.join(storage.modelsDir.path, name);
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  test('deleteModel removes the Hugging Face SHA256 sidecar', () async {
    final path = await writeModel('keep-Q6_K.gguf', const [
      0x47,
      0x47,
      0x55,
      0x46,
    ]);
    const sha =
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    await saveHuggingFaceSha256(path, sha);
    expect(File(modelShaSidecarPath(path)).existsSync(), isTrue);

    await models.deleteModel(path);

    expect(File(path).existsSync(), isFalse);
    expect(File(modelShaSidecarPath(path)).existsSync(), isFalse);
    expect(await readHuggingFaceSha256(path), isNull);
  });

  test('importLocalModel overwrite drops the previous sidecar', () async {
    final dest = await writeModel('local-Q4_K_M.gguf', const [1, 2, 3, 4]);
    const sha =
        'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    await saveHuggingFaceSha256(dest, sha);
    expect(await readHuggingFaceSha256(dest), sha);

    final source = File(p.join(root.path, 'local-Q4_K_M.gguf'));
    await source.writeAsBytes(const [9, 9, 9, 9, 9], flush: true);
    await models.importLocalModel(source.path);

    expect(File(modelShaSidecarPath(dest)).existsSync(), isFalse);
    expect(await readHuggingFaceSha256(dest), isNull);
    expect(await File(dest).readAsBytes(), const [9, 9, 9, 9, 9]);
  });
}
