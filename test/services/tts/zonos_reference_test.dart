// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';
import 'package:front_porch_ai/services/tts_voice_info.dart';

const accent = (kind: ZonosAccentKind.irish, strength: 2.0);
const voices = [
  TtsVoiceInfo(id: 'savannah', name: 'Savannah', gender: '', language: '', engine: 'zonos3'),
  TtsVoiceInfo(id: 'wyatt', name: 'Wyatt', gender: '', language: '', engine: 'zonos3'),
];

Uint8List pcmReference({int frames = 8000, int amplitude = 1024}) {
  final wav = zonosWavHeader(frames * 2, 8000, dataSize: frames * 2);
  for (var n = 0; n < frames; n++) {
    wav.setInt16(44 + n * 2, n.isEven ? amplitude : -amplitude, Endian.little);
  }
  return wav.buffer.asUint8List();
}

void main() {
  test('draft and saved global selection resolve to Wyatt; missing assignments speak without borrowed steering', () {
    expect(resolveZonosVoice(voices, voiceKey: '', globalVoice: 'wyatt', accent: accent), (voice: 'wyatt', accent: accent));
    expect(resolveZonosVoice(voices, voiceKey: null, globalVoice: 'wyatt', accent: accent), (voice: 'wyatt', accent: accent));
    expect(resolveZonosVoice(voices, voiceKey: 'absent', globalVoice: 'wyatt', accent: accent), (voice: 'wyatt', accent: null));
    expect(resolveZonosVoice(voices, voiceKey: 'savannah', globalVoice: 'wyatt', accent: accent), (voice: 'savannah', accent: accent));
  });

  test('the reference parser accepts PCM and rejects silence, short recordings and malformed chunks', () async {
    final valid = pcmReference();
    final ref = await parseZonosReference(valid);
    expect(ref.samples.length, 8000);
    expect(ref.samples.take(2), [0.03125, -0.03125]);
    expect(ref.rate, 8000);
    expect(ref.wave.buffer.asUint8List(), valid);
    expect(() => readZonosReference(pcmReference(amplitude: 0)), throwsFormatException);
    expect(() => readZonosReference(pcmReference(frames: 1000)), throwsFormatException);
    expect(() => readZonosReference(valid.sublist(0, valid.length - 1)), throwsFormatException);
  });

  test('failed preparation leaves no voice; a successful duplicate retains its local opaque ID', () async {
    final root = await Directory.systemTemp.createTemp('zonos-catalog-test-');
    addTearDown(() => root.delete(recursive: true));
    final catalog = ZonosVoiceCatalog(root);
    final reference = readZonosReference(pcmReference());

    expect(await catalog.import(name: 'Interrupted', reference: reference, owned: () => true, prepare: (_, _) async => null), isNull);
    expect(await catalog.list(), isEmpty);

    final first = await catalog.import(name: 'Sample voice', reference: reference, owned: () => true, prepare: (_, _) async => Uint8List(192 * 4));
    final again = await catalog.import(
      name: 'Duplicate',
      reference: reference,
      owned: () => true,
      prepare: (_, _) async => throw StateError('Duplicate must reuse its prepared voice'),
    );
    expect(first?.id, matches(r'^zonos-ref-[0-9a-f-]{36}$'));
    expect(again?.id, first?.id);
    expect((await ZonosVoiceCatalog(root).list()).single.name, 'Sample voice');
  });
  test('overlapping imports reuse one ID and canceled preparation never publishes a voice', () async {
    final root = await Directory.systemTemp.createTemp('zonos-catalog-overlap-test-');
    addTearDown(() => root.delete(recursive: true));
    final catalog = ZonosVoiceCatalog(root);
    final reference = readZonosReference(pcmReference());
    final firstStarted = Completer<void>();
    final release = Completer<Uint8List>();
    final first = catalog.import(
      name: 'First',
      reference: reference,
      owned: () => true,
      prepare: (_, _) {
        firstStarted.complete();
        return release.future;
      },
    );
    await firstStarted.future;
    final second = await catalog.import(name: 'Second', reference: reference, owned: () => true, prepare: (_, _) async => Uint8List(768));
    release.complete(Uint8List(768));
    expect((await first)?.id, second?.id);

    var owned = true;
    final canceled = await catalog.import(
      name: 'Canceled',
      reference: readZonosReference(pcmReference(amplitude: 2048)),
      owned: () => owned,
      prepare: (_, _) async {
        owned = false;
        return Uint8List(768);
      },
    );
    expect(canceled, isNull);
    expect((await catalog.list()).map((voice) => voice.name), ['Second']);
  });

}
