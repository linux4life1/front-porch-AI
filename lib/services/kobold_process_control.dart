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

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

Future<void> killOrphanedKoboldProcesses(void Function(String) log, {required String binDir}) async {
  try {
    var killed = false;
    Future<void> run(String command, List<String> args) async {
      final result = await Process.run(command, args);
      killed = killed || result.exitCode == 0;
    }

    if (Platform.isWindows) {
      await run('taskkill', ['/F', '/IM', 'koboldcpp.exe']);
      await run('taskkill', ['/F', '/IM', 'koboldcpp_nocuda.exe']);
      await run('taskkill', ['/F', '/IM', 'koboldcpp-oldpc.exe']);
    } else {
      final patterns = koboldOwnedPatterns(binDir, isFolder: true);
      if (patterns.isEmpty) {
        log('Engine folder unknown; left any other KoboldCPP alone.');
        return;
      }
      for (final pattern in patterns) {
        await run('pkill', ['-KILL', '-f', pattern]);
      }
    }
    log(
      killed
          ? 'Killed orphaned KoboldCPP processes.'
          : 'No orphaned KoboldCPP process was running; nothing was stopped.',
    );
  } catch (e) {
    debugPrint('[KoboldService] killOrphanedBackend failed (OK): $e');
  }
}

Future<void> terminateKoboldTree(
  Process process, {
  required String? executablePath,
  required void Function(String) log,
}) async {
  final pid = process.pid;
  if (Platform.isWindows) {
    try {
      await Process.run('taskkill', ['/F', '/T', '/PID', pid.toString()]);
      log('Force killed process tree.');
    } catch (e) {
      log('Taskkill failed, trying standard kill: $e');
      process.kill();
    }
  } else {
    try {
      log('Killing child processes of PID $pid...');
      await Process.run('pkill', ['-TERM', '-P', pid.toString()]);

      process.kill(ProcessSignal.sigterm);
      log('Sent SIGTERM to parent and children.');

      bool exited = false;
      for (int i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        try {
          final check = await Process.run('kill', ['-0', pid.toString()]);
          if (check.exitCode != 0) {
            exited = true;
            break;
          }
        } catch (_) {
          exited = true;
          break;
        }
      }

      if (!exited) {
        log('Process did not exit gracefully, sending SIGKILL...');
        await Process.run('pkill', ['-KILL', '-P', pid.toString()]);
        process.kill(ProcessSignal.sigkill);
      }

      await _sweepByName(executablePath, log);
    } catch (e) {
      log('Process cleanup failed, using fallback: $e');
      process.kill(ProcessSignal.sigkill);
      await _sweepByName(executablePath, log);
    }
  }

  try {
    await process.exitCode.timeout(const Duration(seconds: 2));
  } catch (_) { /* no-op */ }
}

Future<void> _sweepByName(String? executablePath, void Function(String) log) async {
  if (executablePath == null) return;
  final exeName = path.basename(executablePath);
  try {
    log('Cleaning up any remaining $exeName processes...');
    for (final pattern in koboldOwnedPatterns(executablePath, isFolder: false)) {
      await Process.run('pkill', ['-KILL', '-f', pattern]);
    }
  } catch (_) { /* no-op */ }
}

const String _engineNamePrefix = 'koboldcpp';

@visibleForTesting
List<String> koboldOwnedPatterns(String ownedPath, {required bool isFolder}) {
  if (!path.isAbsolute(ownedPath) || path.split(ownedPath).length <= 2) {
    return const [];
  }
  final folder = isFolder ? ownedPath : path.dirname(ownedPath);
  final folders = <String>{folder};
  try {
    folders.add(Directory(folder).resolveSymbolicLinksSync());
  } on FileSystemException { /* no-op */ }
  return {
    for (final f in folders)
      isFolder
          ? '^${RegExp.escape(path.join(f, _engineNamePrefix))}'
          : '^${RegExp.escape(path.join(f, path.basename(ownedPath)))}( |\$)',
  }.toList();
}
