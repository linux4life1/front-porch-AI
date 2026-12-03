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

part of 'update_service.dart';

extension UpdateServiceInstall on UpdateService {
  Future<void> _installNowImpl() async {
    if (_pendingInstallerPath == null) return;
    try {
      if (_shutdownCallback != null) {
        await _shutdownCallback!();
      }
      if (Platform.isLinux) {
        await _replaceAppImage(_pendingInstallerPath!);
        await _relaunchAppImage();
      } else if (Platform.isMacOS) {
        await _replaceMacApp(_pendingInstallerPath!);
        await _relaunchMacApp();
      } else {
        await _launchWindowsInstaller(_pendingInstallerPath!);
      }
      Platform.isMacOS ? exitWithoutNativeFinalizers(0) : exit(0);
    } catch (e) {
      debugPrint('Install now failed: $e');
      rethrow;
    }
  }

  Future<void> _installOnCloseImpl() async {
    if (_pendingInstallerPath == null) return;
    try {
      if (_shutdownCallback != null) {
        await _shutdownCallback!();
      }
      if (Platform.isLinux) {
        await _replaceAppImage(_pendingInstallerPath!);
      } else if (Platform.isMacOS) {
        await _replaceMacApp(_pendingInstallerPath!);
      } else {
        await _launchWindowsInstaller(_pendingInstallerPath!);
      }
    } catch (e) {
      debugPrint('Install on close failed: $e');
    }
  }

  Future<void> _launchWindowsInstaller(String path) async {
    final needsLicenseAcceptance = _currentVersion.startsWith('0.8');
    final silentFlag = needsLicenseAcceptance ? '/SILENT' : '/VERYSILENT';

    var installDir = File(Platform.resolvedExecutable).parent.path;
    while (installDir.endsWith('\\')) {
      installDir = installDir.substring(0, installDir.length - 1);
    }

    await Process.start(path, [
      silentFlag,
      '/DIR=$installDir',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
    ]);
  }

  Future<void> _replaceAppImage(String downloadedPath) async {
    final currentAppImage = Platform.environment['APPIMAGE'];
    if (currentAppImage == null || currentAppImage.isEmpty) {
      debugPrint('APPIMAGE env var not set — cannot replace');
      return;
    }
    debugPrint('Replacing AppImage: $currentAppImage with $downloadedPath');

    final staging = '$currentAppImage.new';
    final cpResult = await Process.run('cp', [downloadedPath, staging]);
    if (cpResult.exitCode != 0) {
      await Process.run('rm', ['-f', staging]);
      throw Exception('Failed to copy new AppImage: ${cpResult.stderr}');
    }
    await Process.run('chmod', ['+x', staging]);
    final mvResult = await Process.run('mv', ['-f', staging, currentAppImage]);
    if (mvResult.exitCode != 0) {
      await Process.run('rm', ['-f', staging]);
      throw Exception('Failed to swap new AppImage in: ${mvResult.stderr}');
    }
    debugPrint('AppImage replaced successfully');
  }

  Future<void> _relaunchAppImage() async {
    final currentAppImage = Platform.environment['APPIMAGE'];
    if (currentAppImage == null || currentAppImage.isEmpty) return;
    debugPrint('Relaunching AppImage: $currentAppImage');
    await Process.start(currentAppImage, [], mode: ProcessStartMode.detached);
  }

  String get _currentMacAppPath {
    final exe = Platform.resolvedExecutable;
    return File(exe).parent.parent.parent.path;
  }

  Future<void> _replaceMacApp(String installerPath) async {
    final currentApp = _currentMacAppPath;
    final appParent = File(currentApp).parent.path;
    final appName = currentApp.split('/').last;
    final destPath = '$appParent/$appName';
    final currentPid = pid; // Current process PID (dart:io top-level getter)

    debugPrint('macOS update: will handle PKG $installerPath after PID $currentPid exits (replacing $currentApp)');

    final scriptPath = '${Directory.systemTemp.path}/fp_update_${DateTime.now().millisecondsSinceEpoch}.sh';

    String _shellEscape(String p) => p.replaceAll("'", r"'\''");
    final escInstaller = _shellEscape(installerPath);
    final escScript = _shellEscape(scriptPath);

    final script =
        '''#!/bin/bash
# Wait for the current app process to exit (max 30s)
for i in {1..60}; do
  if ! kill -0 $currentPid 2>/dev/null; then
    break
  fi
  sleep 0.5
done

# Primary .pkg path (signed+notarized+stapled): just hand it to the system
# Installer. User authenticates in the standard UI; the installer places
# the new bundle (preserving sidecars etc.) and handles launch.
open '$escInstaller'

# Clean up the downloaded package and this script (best effort; see race note).
# For .pkg we omit rm of the payload itself (let Installer.app / system manage
# the temp file to avoid TOCTOU/race with the launched Installer process).
rm -f '$escScript' || true

# No explicit relaunch here — Installer.app or the user will start the new app.
# (The old bundle at $destPath may be replaced in-place by the package.)
''';

    await File(scriptPath).writeAsString(script);
    await Process.run('chmod', ['+x', scriptPath]);

    await Process.start('/bin/bash', [scriptPath], mode: ProcessStartMode.detached);
    debugPrint('macOS update script launched: $scriptPath');
  }

  Future<void> _relaunchMacApp() async {}
}
