// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:async';
import 'dart:io';

class OpenCodeSpawnRequest {
  const OpenCodeSpawnRequest({required this.executable, required this.arguments, required this.environment, this.workingDirectory, this.logPath});

  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  final String? workingDirectory;
  final String? logPath;
}

typedef OpenCodeSpawn = Future<OpenCodeProcessHandle> Function(OpenCodeSpawnRequest request);

class OpenCodeProcessHandle {
  OpenCodeProcessHandle({required this.pid, required this._kill, Future<int>? exitCode})
    : tracksExit = exitCode != null,
      exitCode = exitCode ?? Future<int>.value(0);

  factory OpenCodeProcessHandle.fake({required int pid, void Function()? onKill}) {
    return OpenCodeProcessHandle(pid: pid, kill: (_) => onKill?.call());
  }

  final int pid;
  final void Function(ProcessSignal signal) _kill;
  final Future<int> exitCode;

  final bool tracksExit;

  void kill([ProcessSignal signal = ProcessSignal.sigterm]) => _kill(signal);
}

typedef OpenCodeOrphanSweep = Future<int> Function(String binaryPath);

/// Only a reparented process with our exact launch arguments qualifies.
/// An active workspace's server still has a live parent. Fail closed on
/// truncated output, wrapper processes and unfamiliar launch arguments.
List<int> openCodeOrphanPidsFromPs(String psOutput, String binaryPath, {int? currentPid}) {
  if (binaryPath.isEmpty) return const [];
  final server = RegExp(
    r'^\s*(\d+)\s+1\s+' + RegExp.escape(binaryPath) + r' serve --hostname 127\.0\.0\.1 --port (\d+) --print-logs --log-level DEBUG$',
  );
  final out = <int>[];
  for (final raw in psOutput.split('\n')) {
    final match = server.firstMatch(raw);
    if (match == null) continue;
    final id = int.tryParse(match[1]!);
    final port = int.tryParse(match[2]!);
    if (id != null && id > 1 && id != currentPid && port != null && port > 0 && port <= 65535) out.add(id);
  }
  return out;
}

Future<int> openCodeSweepOrphans(String binaryPath) async {
  if (Platform.isWindows || binaryPath.isEmpty) return 0;
  try {
    final result = await Process.run('ps', ['-axww', '-o', 'pid=,ppid=,command=']);
    if (result.exitCode != 0) {
      stderr.writeln('[OpenCode] orphan check failed: ${result.stderr}');
      return 0;
    }
    final candidates = openCodeOrphanPidsFromPs(result.stdout.toString(), binaryPath, currentPid: pid);
    var stopped = 0;
    for (final id in candidates) {
      // Check ownership again immediately before signalling. Never send a
      // delayed SIGKILL to a PID that may have been recycled.
      final check = await Process.run('ps', ['-ww', '-p', '$id', '-o', 'pid=,ppid=,command=']);
      if (check.exitCode == 0 &&
          openCodeOrphanPidsFromPs(check.stdout.toString(), binaryPath).contains(id) &&
          Process.killPid(id, ProcessSignal.sigterm)) {
        stopped++;
      }
    }
    return stopped;
  } catch (e) {
    stderr.writeln('[OpenCode] orphan sweep failed: $e');
    return 0;
  }
}

OpenCodeProcessHandle openCodeHandleForProcess(Process process) {
  return OpenCodeProcessHandle(pid: process.pid, kill: process.kill, exitCode: process.exitCode);
}

Future<OpenCodeProcessHandle> openCodeSpawnProcess(OpenCodeSpawnRequest request) async {
  final process = await Process.start(
    request.executable,
    request.arguments,
    environment: {
      for (final item in Platform.environment.entries)
        if (!item.key.toUpperCase().startsWith('OPENCODE_')) item.key: item.value,
      ...request.environment,
    },
    workingDirectory: request.workingDirectory,
    includeParentEnvironment: false,
  );
  final logPath = request.logPath;
  if (logPath != null && logPath.isNotEmpty) {
    final log = File(logPath).openWrite(mode: FileMode.append);
    void pipe(Stream<List<int>> stream) {
      stream.listen(log.add, onError: (_) {});
    }

    pipe(process.stdout);
    pipe(process.stderr);
    unawaited(
      process.exitCode.whenComplete(() async {
        await log.flush();
        await log.close();
      }),
    );
  }
  return openCodeHandleForProcess(process);
}
