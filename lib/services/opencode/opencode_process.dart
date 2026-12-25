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

/// PIDs of `opencode serve` processes launched from [binaryPath], parsed from
/// `ps -ax -o pid=,command=` output. Excludes [currentPid].
List<int> openCodeOrphanPidsFromPs(String psOutput, String binaryPath, {int? currentPid}) {
  if (binaryPath.isEmpty) return const <int>[];
  final out = <int>[];
  final line = RegExp(r'^(\d+)\s+(.*)$');
  for (final raw in psOutput.split('\n')) {
    final match = line.firstMatch(raw.trimLeft());
    if (match == null) continue;
    final pid = int.tryParse(match.group(1)!);
    if (pid == null || pid == currentPid) continue;
    final command = match.group(2)!;
    if (!command.contains(binaryPath)) continue;
    if (!RegExp(r'\bserve\b').hasMatch(command)) continue;
    out.add(pid);
  }
  return out;
}

/// Stops any `opencode serve` left behind by an earlier app run or a crash so
/// only one server ever owns the closet (a second one causes 404s on replies).
Future<int> openCodeSweepOrphans(String binaryPath) async {
  if (Platform.isWindows || binaryPath.isEmpty) return 0;
  try {
    final result = await Process.run('ps', ['-ax', '-o', 'pid=,command=']);
    if (result.exitCode != 0) return 0;
    final pids = openCodeOrphanPidsFromPs(result.stdout.toString(), binaryPath, currentPid: pid);
    if (pids.isEmpty) return 0;
    for (final p in pids) {
      Process.killPid(p, ProcessSignal.sigterm);
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    for (final p in pids) {
      Process.killPid(p, ProcessSignal.sigkill);
    }
    return pids.length;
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
