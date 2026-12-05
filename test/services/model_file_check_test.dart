// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for the KoboldCpp model-file pre-flight (issue #137).
//
// The regression these lock down: a model file that Dart's `existsSync()`
// happily reports as present, but that KoboldCpp cannot actually open, used to
// produce nothing but "Process exited with code 2" in the backend log.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/model_file_check.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fpai_model_check_');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// Writes [bytes] to a file in the temp dir and returns its path.
  Future<String> writeFile(String name, List<int> bytes) async {
    final file = File(p.join(tempDir.path, name));
    await file.writeAsBytes(bytes);
    return file.path;
  }

  group('ModelFileCheck.validate', () {
    test('accepts a real GGUF, blames a bad download, stays out of preset mode '
        'and never leaks a raw exit code', () async {
      // "GGUF" magic followed by arbitrary payload.
      final good = await writeFile('good.gguf', [
        0x47, 0x47, 0x55, 0x46, ...List<int>.filled(64, 0),
      ]);
      expect(await ModelFileCheck.validate(good), isNull);

      final missing = p.join(tempDir.path, 'nope.gguf');
      final missingResult = await ModelFileCheck.validate(missing);
      expect(missingResult, isNotNull);
      expect(missingResult, contains('not found'));
      expect(missingResult, contains(missing));

      // A dehydrated placeholder that the sync client replaced with a stub,
      // or simply a truncated download, both land here.
      final stubbed = await writeFile('bogus.gguf', 'not a model'.codeUnits);
      final stubbedResult = await ModelFileCheck.validate(stubbed);
      expect(stubbedResult, isNotNull);
      expect(stubbedResult, contains('Not a valid GGUF'));
      expect(stubbedResult, contains('partial or corrupted download'));

      final tiny = await writeFile('tiny.gguf', [0x47, 0x47]);
      expect(await ModelFileCheck.validate(tiny), contains('Not a valid GGUF'));

      final empty = await writeFile('empty.gguf', const []);
      expect(
        await ModelFileCheck.validate(empty), contains('Not a valid GGUF'),
      );

      // Preset (.kcpps) launches pass an empty model path on purpose — the
      // preset owns the model and KoboldCpp resolves it itself.
      expect(await ModelFileCheck.validate(''), isNull);

      // A rejection never leaks a raw exit code to the user.
      final junk = await writeFile('bogus.gguf', 'nope'.codeUnits);
      final junkResult = await ModelFileCheck.validate(junk);
      expect(junkResult, isNot(contains('exit')));
      expect(junkResult, isNot(contains('code 2')));
    });
  });

  group('ModelFileCheck.explainExitCode2', () {
    test('names the offending file and gives the cloud-storage hint, and '
        'degrades gracefully when the path is unknown', () {
      final named = ModelFileCheck.explainExitCode2(r'C:\models\thing.gguf');
      expect(named, contains(r'C:\models\thing.gguf'));
      expect(named, contains('OneDrive'));
      expect(named, contains('Always keep on this device'));

      final unknown = ModelFileCheck.explainExitCode2('');
      expect(unknown, contains('the model file'));
      expect(unknown, contains(ModelFileCheck.cloudStorageHint));
    });
  });
}
