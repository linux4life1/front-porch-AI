// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The model fixture must report its real length. Windows must not allocate
// that length: a seek past the end filled the disk with 20 GB files.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'grow_model_file.dart';
import 'settings_page_harness.dart';

void main() {
  test('a grown model file keeps its length and stays sparse', () async {
    final dir = await Directory.systemTemp.createTemp('fpai sparse grow');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}header.bin';
    await File(path).writeAsBytes([1, 2, 3, 4]);
    const bytes = 64 * 1024 * 1024;
    await growModelFile(path, bytes);
    expect(await File(path).length(), bytes);
    final head = await File(path).openRead(0, 4).fold<List<int>>([], (a, b) {
      a.addAll(b);
      return a;
    });
    expect(head, [1, 2, 3, 4]);
    if (!Platform.isWindows) return;
    final flag = await Process.run('fsutil', ['sparse', 'queryflag', path]);
    expect(flag.exitCode, 0);
    expect(flag.stdout.toString().toLowerCase(), contains('sparse'));
  });

  test(
    'the Qwen fixture reports its real size and does not fill the disk',
    () async {
      final dir = await Directory.systemTemp.createTemp('fpai sparse qwen');
      addTearDown(() => dir.delete(recursive: true));
      final side =
          jsonDecode(
                File(
                  'test/fixtures/gguf_headers/Qwen3.6-35B-A3B-Q4_K_XL.json',
                ).readAsStringSync(),
              )
              as Map;
      final before = Platform.isWindows ? await _freeBytes() : 0;
      final model = await writeGgufModel(
        dir,
        'Qwen3.6-35B-A3B-Q4_K_XL',
        'a-Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf',
      );
      expect(await File(model).length(), side['fixture_file_bytes']);
      if (!Platform.isWindows) return;
      final used = before - await _freeBytes();
      // A real 22 GB allocation would move free space by far more than 1 GB.
      expect(used, lessThan(1024 * 1024 * 1024));
    },
  );
}

Future<int> _freeBytes() async {
  final result = await Process.run('powershell', [
    '-NoProfile',
    '-Command',
    '(Get-PSDrive -Name C).Free',
  ]);
  return int.parse((result.stdout as String).trim());
}
