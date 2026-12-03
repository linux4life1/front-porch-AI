// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';

KoboldAppSettings _settings({
  bool layersManual = false,
  int manualLayers = 30,
  KoboldGpuBackend backend = KoboldGpuBackend.cuda,
  bool rocm = false,
  bool flashAttention = true,
  KvQuant kvQuant = KvQuant.f16,
  bool mlock = false,
  int contextSize = 16384,
  bool rocmFailed = false,
}) => KoboldAppSettings(
  contextSize: contextSize,
  batchSize: 512,
  layersManual: layersManual,
  manualLayers: manualLayers,
  backend: backend,
  gpuId: 0,
  rocm: rocm,
  flashAttention: flashAttention,
  kvQuant: kvQuant,
  mlock: mlock,
  rocmFlashAttentionFailed: rocmFailed,
);

Map<String, dynamic> _map(KoboldAppSettings settings, {KoboldModelFacts model = const KoboldModelFacts()}) =>
    kcppsMap(koboldAppConfig(modelPath: '/m/a.gguf', settings: settings, model: model));

void main() {
  test('by default KoboldCpp fits the model: automatic layers, no lock, '
      'no forced fit', () {
    final map = _map(_settings());
    expect(map['gpulayers'], -1);
    expect(map['usemlock'], isFalse);
    expect(map.containsKey('autofit'), isFalse);
    expect(map.containsKey('moecpu'), isFalse);
  });

  test('the context size the user asked for is never resized', () {
    expect(_map(_settings(contextSize: 32768))['contextsize'], 32768);
    expect(_map(_settings(contextSize: 2048))['contextsize'], 2048);
  });

  test('a manual layer count is written as given', () {
    expect(_map(_settings(layersManual: true, manualLayers: 20))['gpulayers'], 20);
    expect(_map(_settings(layersManual: true, manualLayers: 0))['gpulayers'], 0);
  });

  group('a MoE model', () {
    const moe = KoboldModelFacts(isMoe: true);

    test('on automatic layers is left entirely to KoboldCpp', () {
      final map = _map(_settings(mlock: true), model: moe);
      expect(map['gpulayers'], -1);
      expect(map.containsKey('moecpu'), isFalse);
      expect(map['usemlock'], isFalse);
    });

    test('with a manual layer count keeps its experts in system memory and '
        'is never locked there', () {
      final map = _map(_settings(layersManual: true, manualLayers: 30, mlock: true), model: moe);
      expect(map['gpulayers'], 30);
      expect(map['moecpu'], 999);
      expect(map['usemlock'], isFalse);
    });

    test('on Apple Silicon is not split: system and graphics memory are '
        'one pool', () {
      final map = _map(
        _settings(layersManual: true),
        model: const KoboldModelFacts(isMoe: true, expertsShareGpuMemory: true),
      );
      expect(map.containsKey('moecpu'), isFalse);
    });
  });

  test('the memory lock needs both the setting and a manual layer count', () {
    expect(_map(_settings(mlock: true))['usemlock'], isFalse);
    expect(_map(_settings(mlock: true, layersManual: true))['usemlock'], isTrue);
    expect(_map(_settings(layersManual: true))['usemlock'], isFalse);
  });

  test('the app\'s own settings always write sliding window off with fast '
      'forward on, whatever the model', () {
    for (final model in const [KoboldModelFacts(), KoboldModelFacts(architecture: 'gemma4')]) {
      final map = _map(_settings(), model: model);
      expect(map['noswa'], isTrue);
      expect(map['nofastforward'], isFalse);
      expect(map['noshift'], isFalse);
    }
  });

  test('a compressed cache turns flash attention on, on ROCm too, unless it '
      'already died there', () {
    expect(_map(_settings(flashAttention: false))['noflashattention'], isTrue);
    expect(_map(_settings(flashAttention: false, kvQuant: KvQuant.q5_1))['noflashattention'], isFalse);
    expect(_map(_settings(flashAttention: false, kvQuant: KvQuant.bf16))['noflashattention'], isTrue);
    expect(_map(_settings(rocm: true, kvQuant: KvQuant.q4_0))['noflashattention'], isFalse);
    final failed = _map(_settings(rocm: true, kvQuant: KvQuant.q4_0, rocmFailed: true));
    expect(failed['noflashattention'], isTrue);
    expect(failed['quantkv'], 'f16', reason: 'compression needs it');
  });
}
