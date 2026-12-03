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
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

enum TailscaleInstallOutcome {
  installed,

  launchedInstaller,

  openedDownloadPage,

  needsManualCommand,

  unsupported,

  failed,
}

class TailscaleInstallResult {
  const TailscaleInstallResult(this.outcome, {this.command, this.downloadUrl});

  final TailscaleInstallOutcome outcome;

  final String? command;

  final String? downloadUrl;
}

class TailscaleInstaller {
  static const String macPkgUrl = 'https://pkgs.tailscale.com/stable/Tailscale-latest-macos.pkg';
  static const String wingetId = 'Tailscale.Tailscale';
  static const String linuxCommand = 'curl -fsSL https://tailscale.com/install.sh | sh';
  static const String windowsDownloadUrl = 'https://tailscale.com/download/windows';
  static const String linuxDownloadUrl = 'https://tailscale.com/download/linux';

  static bool get isSupported => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  Future<TailscaleInstallResult> install() async {
    try {
      if (Platform.isMacOS) return await _installMac();
      if (Platform.isWindows) return await _installWindows();
      if (Platform.isLinux) return await _installLinux();
    } catch (e) {
      debugPrint('[TailscaleInstaller] install error: $e');
      return const TailscaleInstallResult(TailscaleInstallOutcome.failed);
    }
    return const TailscaleInstallResult(TailscaleInstallOutcome.unsupported);
  }

  Future<TailscaleInstallResult> _installMac() async {
    final res = await http.get(Uri.parse(macPkgUrl)).timeout(const Duration(seconds: 120));
    if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
      await _open(macPkgUrl);
      return const TailscaleInstallResult(TailscaleInstallOutcome.openedDownloadPage, downloadUrl: macPkgUrl);
    }
    final file = File(p.join(Directory.systemTemp.path, 'Tailscale-macos.pkg'));
    await file.writeAsBytes(res.bodyBytes);
    final open = await Process.run('open', [file.path]);
    return open.exitCode == 0
        ? const TailscaleInstallResult(TailscaleInstallOutcome.launchedInstaller)
        : const TailscaleInstallResult(TailscaleInstallOutcome.failed);
  }

  Future<TailscaleInstallResult> _installWindows() async {
    if (!await _commandAvailable('winget', const ['--version'])) {
      await _open(windowsDownloadUrl);
      return const TailscaleInstallResult(TailscaleInstallOutcome.openedDownloadPage, downloadUrl: windowsDownloadUrl);
    }
    final r = await Process.run('winget', [
      'install',
      '--id',
      wingetId,
      '-e',
      '--accept-package-agreements',
      '--accept-source-agreements',
    ]);
    if (r.exitCode == 0) {
      return const TailscaleInstallResult(TailscaleInstallOutcome.installed);
    }
    await _open(windowsDownloadUrl);
    return const TailscaleInstallResult(TailscaleInstallOutcome.openedDownloadPage, downloadUrl: windowsDownloadUrl);
  }

  Future<TailscaleInstallResult> _installLinux() async {
    if (!await _commandAvailable('which', const ['pkexec'])) {
      await _open(linuxDownloadUrl);
      return const TailscaleInstallResult(
        TailscaleInstallOutcome.needsManualCommand,
        command: linuxCommand,
        downloadUrl: linuxDownloadUrl,
      );
    }
    final r = await Process.run('pkexec', ['sh', '-c', linuxCommand]);
    if (r.exitCode == 0) {
      return const TailscaleInstallResult(TailscaleInstallOutcome.installed);
    }
    return const TailscaleInstallResult(
      TailscaleInstallOutcome.needsManualCommand,
      command: linuxCommand,
      downloadUrl: linuxDownloadUrl,
    );
  }

  Future<bool> _commandAvailable(String exe, List<String> probe) async {
    try {
      return (await Process.run(exe, probe)).exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}
