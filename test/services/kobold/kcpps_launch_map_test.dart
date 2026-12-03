// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';

const _fixture = 'test/fixtures/kcpps/koboldcpp_1_117_1_export.kcpps';

const _overlay = {'model_param', 'jinja', 'mmproj', 'noswa'};

Map<String, dynamic> _launch(
  Map<String, dynamic> preset, {
  String modelPath = '',
  String mmprojPath = '',
  void Function(String)? onNote,
}) => kcppsPresetLaunchMap(preset, modelPath: modelPath, mmprojPath: mmprojPath, onNote: onNote);

void main() {
  group('a config saved by KoboldCpp 1.117.1 itself', () {
    late Map<String, dynamic> original;

    setUp(() {
      original = (readKcpps(File(_fixture).readAsStringSync()) as KcppsOk).raw;
    });

    test('the reader hands back the file exactly as it was written', () {
      expect(original, (jsonDecode(File(_fixture).readAsStringSync()) as Map).cast());
      expect(original.length, greaterThan(100));
    });

    test('every setting reaches the launch as written, apart from the few '
        'the app owns', () {
      final ready = _launch(original, modelPath: '/models/picked.gguf', mmprojPath: '/models/proj.gguf');
      expect(ready.keys.toSet(), original.keys.toSet());
      for (final key in original.keys.toSet().difference(_overlay)) {
        expect(ready[key], original[key], reason: key);
      }
      expect(ready['model_param'], '/models/picked.gguf');
      expect(ready['jinja'], isTrue);
      expect(ready['mmproj'], '/models/proj.gguf');
      expect(ready['noswa'], isTrue);
    });

    test('with no model or vision file from the app, the file keeps its '
        'own', () {
      final ready = _launch(original);
      expect(ready['model_param'], original['model_param']);
      expect(ready['mmproj'], original['mmproj']);
    });
  });

  test('settings the app has no control for are not dropped, clamped or '
      'replaced, and nothing the file left out is filled in', () {
    for (final preset in <Map<String, dynamic>>[
      {
        'noswa': true,
        'usecuda': ['normal', '1', 'nommq', 'rowsplit'],
      },
      {
        'noswa': true,
        'usecuda': ['lowvram', '0', 'mmq'],
      },
      {
        'noswa': true,
        'usevulkan': [0, 1],
        'tensor_split': [1, 1],
      },
      {'noswa': true, 'gpulayers': 48, 'moecpu': 12},
      {'noswa': false, 'nofastforward': true, 'swapadding': 512, 'smartcache': 40},
      {'noswa': true, 'gpulayers': -1},
    ]) {
      final ready = _launch(Map.of(preset));
      expect({...ready}..remove('jinja'), preset, reason: 'only the chat template is added to $preset');
      expect(ready['jinja'], isTrue);
    }
  });

  group('sliding window', () {
    test('on in the file, together with fast forward, is switched off and '
        'the log is told', () {
      for (final unsafe in <Map<String, dynamic>>[
        {'noswa': false},
        {'noswa': false, 'nofastforward': false},
        {'useswa': true, 'noswa': false},
      ]) {
        final notes = <String>[];
        final ready = _launch(Map.of(unsafe), onNote: notes.add);
        expect(ready['noswa'], isTrue, reason: '$unsafe');
        expect(ready['nofastforward'], unsafe['nofastforward']);
        expect(ready.containsKey('noshift'), isFalse);
        expect(ready['useswa'], unsafe['useswa'], reason: 'left as written');
        expect(notes.single, contains('sliding window is switched off'));
      }
    });

    test('is otherwise left exactly as the file has it', () {
      for (final asWritten in <Map<String, dynamic>>[
        {'noswa': false, 'nofastforward': true},
        {'noswa': true},
        {'noswa': true, 'nofastforward': true},
        {'contextsize': 4096},
        {'nofastforward': true},
        {'noswa': true, 'useswa': true},
      ]) {
        final notes = <String>[];
        final ready = _launch(Map.of(asWritten), onNote: notes.add);
        expect({...ready}..remove('jinja'), asWritten);
        expect(notes, isEmpty, reason: '$asWritten');
      }
    });
  });

  test('a forced automatic fit that overrides the file\'s own layer count is '
      'pointed out', () {
    final notes = <String>[];
    _launch({'noswa': true, 'autofit': true, 'gpulayers': 30}, onNote: notes.add);
    expect(notes.single, contains('forces automatic fit'));
  });

  test('the preset handed in is not altered', () {
    final preset = <String, dynamic>{'model': '/m/a.gguf', 'jinja': false};
    final ready = _launch(preset, modelPath: '/m/b.gguf', mmprojPath: '/m/proj.gguf');
    expect(preset, {'model': '/m/a.gguf', 'jinja': false});
    expect(ready['model'], '/m/a.gguf');
    expect(ready['model_param'], '/m/b.gguf');
  });
}
