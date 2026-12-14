// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_worker.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';
import 'package:path/path.dart' as p;

ZonosReference _reference() {
  const rate = 24000;
  final wave = zonosWavHeader(rate * 2, rate, dataSize: rate * 2);
  final samples = wave.buffer.asByteData();
  for (var offset = 44; offset < samples.lengthInBytes; offset += 2) {
    samples.setInt16(offset, offset % 4 == 0 ? 500 : -500, Endian.little);
  }
  return readZonosReference(wave.buffer.asUint8List());
}

void main() {
  late Directory models;
  final embedding = Uint8List(192 * 4);

  setUp(() async => models = await Directory.systemTemp.createTemp('voice-creation-publication-'));
  tearDown(() async => models.delete(recursive: true));

  test('Failed character Save keeps the draft out of the catalog and allows retry', () async {
    final catalog = ZonosVoiceCatalog(models);
    String? stagedId;
    final rejected = await catalog.publishPrepared(
      name: 'Lantern Keeper',
      reference: _reference(),
      embedding: embedding,
      owned: () => true,
      save: (voice) async {
        stagedId = voice.id;
        expect(await catalog.list(), isEmpty);
        return false;
      },
    );
    expect(rejected, isNull);
    expect(await Directory(p.join(catalog.directory.path, stagedId!)).exists(), isFalse);

    final saved = await catalog.publishPrepared(
      name: 'Lantern Keeper',
      reference: _reference(),
      embedding: embedding,
      owned: () => true,
      save: (voice) async {
        expect(await catalog.list(), isEmpty);
        expect(voice.id, isNot(stagedId));
        return true;
      },
    );
    expect(saved?.name, 'Lantern Keeper');
    expect((await ZonosVoiceCatalog(models).list()).single.id, saved!.id);
  });

  test('Restart publishes only interrupted voice assets referenced by a stored card', () async {
    final initial = ZonosVoiceCatalog(models);
    final saved = await initial.publishPrepared(
      name: 'Lantern Keeper',
      reference: _reference(),
      embedding: embedding,
      owned: () => true,
    );
    final dir = p.join(initial.directory.path, saved!.id);
    await File(p.join(dir, 'metadata.json')).rename(p.join(dir, 'metadata.pending.json'));
    const abandoned = 'zonos-ref-00000000-0000-0000-0000-000000000002';
    final abandonedDir = await Directory(p.join(initial.directory.path, abandoned)).create();
    await File(p.join(abandonedDir.path, 'metadata.pending.json')).writeAsString('{}');

    final restarted = ZonosVoiceCatalog(models, isReferenced: (id) async => id == saved.id);
    expect(await restarted.list(), isEmpty);
    await restarted.recoverPrepared();
    final published = await restarted.list();
    expect(published.single.id, saved.id);
    expect(await abandonedDir.exists(), isFalse);
    expect(await File(p.join(dir, 'embedding.bin')).readAsBytes(), embedding);
  });

  test('A description uses the UTF-8 byte bound and excludes empty and NUL input', () {
    expect(VoiceCreationWorker.descriptionBytes('  voice  '), [118, 111, 105, 99, 101]);
    expect(VoiceCreationWorker.descriptionBytes('é' * 512), hasLength(1024));
    expect(() => VoiceCreationWorker.descriptionBytes('é' * 513), throwsFormatException);
    expect(() => VoiceCreationWorker.descriptionBytes('  '), throwsFormatException);
    expect(() => VoiceCreationWorker.descriptionBytes('voice\u0000name'), throwsFormatException);
  });
}
