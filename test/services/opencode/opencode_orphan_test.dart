// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';

void main() {
  test('ps output parser finds only servers launched from the closet binary', () {
    const ps = '''
    101 /Applications/Other.app/Contents/MacOS/Other serve --port 1
    202 /tmp/root/opencode-bin/opencode serve --hostname 127.0.0.1 --port 52465 --print-logs
    303 /tmp/root/opencode-bin/opencode
    404 /usr/bin/grep opencode serve
    505 /tmp/root/opencode-bin/opencode serve --hostname 127.0.0.1 --port 52586
    ''';
    expect(openCodeOrphanPidsFromPs(ps, '/tmp/root/opencode-bin/opencode', currentPid: 505), [202]);
    expect(openCodeOrphanPidsFromPs(ps, '/tmp/root/opencode-bin/opencode'), [202, 505]);
    expect(openCodeOrphanPidsFromPs(ps, ''), isEmpty);
  });

  test('starting a fresh server sweeps orphans from earlier runs', () async {
    final root = await Directory.systemTemp.createTemp('opencode-orphan-');
    addTearDown(() => root.delete(recursive: true));
    await Directory('${root.path}/opencode-bin').create(recursive: true);
    await File('${root.path}/opencode-bin/opencode').writeAsString('#!/bin/sh\n');

    final swept = <String>[];
    final manager = OpenCodeManager(
      rootPath: root.path,
      pickPort: () async => 4567,
      spawn: (req) async => OpenCodeProcessHandle.fake(pid: 4242),
      healthGet: (base) async => (healthy: true, version: '1.18.30'),
      sweepOrphans: (binary) async {
        swept.add(binary);
        return 1;
      },
    );

    await manager.start(workingDirectory: root.path);
    expect(swept, [manager.closet.binaryPath]);
    expect(manager.isRunning, isTrue);

    // A healthy server on the same working directory is reused without sweeping.
    await manager.start(workingDirectory: root.path);
    expect(swept, hasLength(1));

    await manager.stop();
  });

  test('the real sweep stops a server left behind by an earlier run', () async {
    if (Platform.isWindows) return;
    final root = await Directory.systemTemp.createTemp('opencode-sweep-');
    addTearDown(() => root.delete(recursive: true));
    await Directory('${root.path}/opencode-bin').create(recursive: true);
    final binary = '${root.path}/opencode-bin/opencode';
    await File(binary).writeAsString('#!/bin/sh\nsleep 30\n');
    await Process.run('chmod', ['+x', binary]);

    final orphan = await Process.start(binary, ['serve', '--hostname', '127.0.0.1', '--port', '0']);
    addTearDown(() => orphan.kill(ProcessSignal.sigkill));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final swept = await openCodeSweepOrphans(binary);
    expect(swept, greaterThanOrEqualTo(1));
    final exit = await orphan.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => -1);
    expect(exit, isNot(-1), reason: 'the orphaned serve process should be gone');
  });
}
