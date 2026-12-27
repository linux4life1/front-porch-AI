// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/download_manager.dart';
import 'package:front_porch_ai/services/model_manager.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_models.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.dart';

/// Voice-design and ZONOS3 packs live under models/ as managed folders of
/// GGUF weights. Model Manager, the KoboldCpp picker and the web model list
/// all read [ModelManager.models], so those packs must stay out of that scan
/// while ordinary LLM files — including ones in user-created subfolders —
/// keep showing up. The files themselves stay on disk.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late StorageService storage;
  late DownloadManager downloads;
  late ModelManager models;

  Future<File> writeGguf(String relativePath) async {
    final file = File(p.join(storage.modelsDir.path, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(const [0x47, 0x47, 0x55, 0x46], flush: true);
    return file;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fpai_voice_pack_scan_');
    storage = StorageService.sandbox(root.path);
    downloads = DownloadManager(targetDir: storage.modelsDir.path);
    models = ModelManager(storage, downloads);
  });

  tearDown(() async {
    models.dispose();
    downloads.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'managed voice-design and ZONOS3 GGUFs are excluded from LLM discovery',
    () async {
      final qwen = await writeGguf(
        p.join(VoiceDesigner.qwen.directoryName, VoiceDesigner.qwen.filename),
      );
      final moss = await writeGguf(
        p.join(VoiceDesigner.moss.directoryName, VoiceDesigner.moss.filename),
      );
      final zonos = await writeGguf(
        p.join(
          'zonos3-mini-2921b8821772b0bd10a04456863d21abf9d2f283',
          'backbone-ptq.gguf',
        ),
      );
      await writeGguf('chat-model.gguf');

      await models.refreshModels();

      final names = models.models.map((e) => p.basename(e.path)).toSet();
      expect(names, contains('chat-model.gguf'));
      expect(names, isNot(contains(VoiceDesigner.qwen.filename)));
      expect(names, isNot(contains(VoiceDesigner.moss.filename)));
      expect(names, isNot(contains('backbone-ptq.gguf')));
      expect(
        await qwen.exists(),
        isTrue,
        reason: 'already-downloaded Qwen weights must stay on disk',
      );
      expect(
        await moss.exists(),
        isTrue,
        reason: 'already-downloaded MOSS weights must stay on disk',
      );
      expect(
        await zonos.exists(),
        isTrue,
        reason: 'already-downloaded ZONOS3 weights must stay on disk',
      );

      final creator = CreatorState();
      addTearDown(creator.dispose);
      creator.scanLocalModels(storage);
      final creatorNames = creator.localModels
          .map((e) => p.basename(e.path))
          .toSet();
      expect(creatorNames, contains('chat-model.gguf'));
      expect(creatorNames, isNot(contains(VoiceDesigner.qwen.filename)));
      expect(creatorNames, isNot(contains(VoiceDesigner.moss.filename)));
      expect(creatorNames, isNot(contains('backbone-ptq.gguf')));
    },
  );

  test('root and user-created subfolder LLM GGUFs stay listed', () async {
    await writeGguf('root-llama.gguf');
    await writeGguf(p.join('my-quants', 'nested-mistral.gguf'));
    await writeGguf(
      p.join(VoiceDesigner.qwen.directoryName, VoiceDesigner.qwen.filename),
    );

    await models.refreshModels();

    final names = models.models.map((e) => p.basename(e.path)).toSet();
    expect(names, containsAll(['root-llama.gguf', 'nested-mistral.gguf']));
    expect(names, isNot(contains(VoiceDesigner.qwen.filename)));
    expect(
      models.downloadedFilenames,
      containsAll(['root-llama.gguf', 'nested-mistral.gguf']),
    );
    expect(
      models.downloadedFilenames,
      isNot(contains(VoiceDesigner.qwen.filename)),
    );

    final creator = CreatorState();
    addTearDown(creator.dispose);
    creator.scanLocalModels(storage);
    final creatorNames = creator.localModels
        .map((e) => p.basename(e.path))
        .toSet();
    expect(
      creatorNames,
      containsAll(['root-llama.gguf', 'nested-mistral.gguf']),
    );
    expect(creatorNames, isNot(contains(VoiceDesigner.qwen.filename)));
  });
}
