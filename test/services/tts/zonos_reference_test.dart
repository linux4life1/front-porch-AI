// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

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

    expect(await catalog.import(name: 'Interrupted', reference: reference, prepare: (_, _) async => null), isNull);
    expect(await catalog.list(), isEmpty);

    final first = await catalog.import(name: 'Sample voice', reference: reference, prepare: (_, _) async => Uint8List(192 * 4));
    final again = await catalog.import(
      name: 'Duplicate',
      reference: reference,
      prepare: (_, _) async => throw StateError('Duplicate must reuse its prepared voice'),
    );
    expect(first?.id, matches(r'^zonos-ref-[0-9a-f-]{36}$'));
    expect(again?.id, first?.id);
    expect((await ZonosVoiceCatalog(root).list()).single.name, 'Sample voice');
  });
}
