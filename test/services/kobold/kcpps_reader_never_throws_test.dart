// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';

void main() {
  test('whatever a setting holds, the file reads, and what was read can be '
      'written back out', () {
    const settings = [
      'model_param',
      'model',
      'contextsize',
      'batchsize',
      'blasbatchsize',
      'threads',
      'gpulayers',
      'autofit',
      'autofitpadding',
      'usemmap',
      'usemlock',
      'quantkv',
      'noflashattention',
      'flashattention',
      'usecuda',
      'usecublas',
      'usehipblas',
      'usevulkan',
      'noswa',
      'useswa',
      'swapadding',
      'nofastforward',
      'noshift',
      'smartcache',
      'jinja',
      'mmproj',
      'mmprojcpu',
      'moecpu',
      'something the app has never heard of',
    ];
    const odd = <Object?>[
      null,
      true,
      7,
      -1,
      2.5,
      1e300,
      'text',
      '',
      <Object?>[],
      [1, 'a', null, 2.5],
      <String, Object?>{},
      {'a': 1},
    ];
    for (final setting in settings) {
      for (final value in odd) {
        final text = jsonEncode({setting: value});
        final read = readKcpps(text);
        expect(read, isA<KcppsOk>(), reason: text);
        read as KcppsOk;
        expect(read.raw, jsonDecode(text), reason: text);
        expect(() => encodeKcpps(kcppsMap(read.config)), returnsNormally, reason: text);
        String launch() => encodeKcpps(kcppsPresetLaunchMap(read.raw, modelPath: '', mmprojPath: ''));
        if (kcppsPresetProblem(read.raw) == null) {
          expect(launch, returnsNormally, reason: text);
        } else {
          expect(launch, throwsA(isA<KoboldPresetProblem>()), reason: text);
        }
      }
    }
  });

  test('a number too large to hold is refused by name, wherever it sits', () {
    for (final text in [
      '{"contextsize": 1e999}',
      '{"something else": -1e999}',
      '{"tensor_split": [1, 1e999]}',
      '{"nested": {"deeper": [{"n": 1e999}]}}',
    ]) {
      expect((readKcpps(text) as KcppsBroken).reason, contains('too large'), reason: text);
    }
  });

  test('text that is not a config at all is reported, not thrown', () {
    expect((readKcpps('{not json') as KcppsBroken).reason, contains('not valid'));
    expect((readKcpps('[1, 2]') as KcppsBroken).reason, contains('not a KoboldCpp config'));
    expect((readKcpps('') as KcppsBroken).reason, contains('not valid'));
    final deep = '{"a": ${'[' * 20000}${']' * 20000}}';
    expect(() => readKcpps(deep), returnsNormally);
  });

  test('the file as written comes back next to the summary of it', () {
    const text = '{"usevulkan": [0, 1], "moecpu": 12, "noswa": true, "extra": "kept"}';
    final read = readKcpps(text) as KcppsOk;
    expect(read.raw, jsonDecode(text));
    expect(read.config.gpuId, 0);
    expect(read.config.moeExpertsOnCpu, isTrue);
  });
}
