// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';

void main() {
  test('ps output parser finds only servers launched from the closet binary', () {
    const binary = '/tmp/example root/opencode-bin/opencode';
    const cmd = '$binary serve --hostname 127.0.0.1 --port 52465 --print-logs --log-level DEBUG';
    const ps =
        '''
    101 1 /usr/bin/editor $cmd
    202 1 $cmd
    303 99 $cmd
    404 1 $cmd --extra
    505 1 $cmd
    606 1 $binary serve
    707 1 /other$cmd
    ''';
    expect(openCodeOrphanPidsFromPs(ps, binary, currentPid: 505), [202]);
    expect(openCodeOrphanPidsFromPs(ps, binary), [202, 505]);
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

  test('the real sweep leaves a live child server alone', () async {
    if (Platform.isWindows) return;
    final root = await Directory.systemTemp.createTemp('opencode-sweep-');
    addTearDown(() => root.delete(recursive: true));
    await Directory('${root.path}/opencode-bin').create(recursive: true);
    final binary = '${root.path}/opencode-bin/opencode';
    await File(binary).writeAsString('#!/bin/sh\nsleep 3\n');
    await Process.run('chmod', ['+x', binary]);

    final orphan = await Process.start(binary, openCodeServeArgs(52465));
    addTearDown(() => orphan.kill(ProcessSignal.sigkill));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final swept = await openCodeSweepOrphans(binary);
    expect(swept, 0);
    final exit = await orphan.exitCode.timeout(const Duration(milliseconds: 300), onTimeout: () => -1);
    expect(exit, -1, reason: 'the active server should still be running');
  });
}
