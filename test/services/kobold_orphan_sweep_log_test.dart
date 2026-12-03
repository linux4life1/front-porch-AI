// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold_process_control.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  final started = <Process>[];

  setUp(() async {
    final temp = await Directory.systemTemp.createTemp('fpai sweep log');
    root = Directory(temp.resolveSymbolicLinksSync());
  });

  tearDown(() async {
    for (final proc in started) {
      proc.kill(ProcessSignal.sigkill);
    }
    started.clear();
    await root.delete(recursive: true);
  });

  test('nothing of the app\'s was running: the log says nothing was stopped, '
      'and another KoboldCpp is left alone', () async {
    final owned = Directory(p.join(root.path, 'koboldcpp_bin'))..createSync();
    final theirs = Directory(p.join(root.path, 'my tools'))..createSync();
    final exe = Link(p.join(theirs.path, 'koboldcpp'))..createSync('/bin/sleep');
    final other = await Process.start(exe.path, const ['30']);
    started.add(other);
    final log = <String>[];

    await killOrphanedKoboldProcesses(log.add, binDir: owned.path);

    expect(log, hasLength(1));
    expect(log.single, isNot(contains('Killed')));
    expect(log.single, contains('nothing was stopped'));
    final alive = await Process.run('kill', ['-0', '${other.pid}']);
    expect(alive.exitCode, 0, reason: 'the other KoboldCpp is still running');
  }, skip: Platform.isWindows ? 'pkill is not used on Windows' : false);
}
