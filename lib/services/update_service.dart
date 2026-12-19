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

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/utils/native_exit.dart';

part 'update_service_download.dart';
part 'update_service_install.dart';

class UpdateService extends ChangeNotifier {
  static const String _repoOwner = 'linux4life1';
  static const String _repoName = 'front-porch-AI';
  static const String _windowsAssetStable = 'Front_Porch_AI_Setup.exe';
  static const String _windowsAssetBeta = 'Front_Porch_AI_Beta_Setup.exe';
  static const String _windowsAssetNightly = 'Front_Porch_AI_Nightly_Setup.exe';
  static const String _linuxAsset = 'Front_Porch_AI-Linux.AppImage';
  static const String _linuxAssetNightly = 'Front_Porch_AI_Nightly-Linux.AppImage';
  static const String _macosAssetPkg = 'Front_Porch_AI.pkg';
  static const String _macosAssetBetaPkg = 'Front_Porch_AI_MacOS.pkg';
  static const String _macosAssetNightlyPkg = 'Front_Porch_AI_Nightly.pkg';
  static const String _prefsKeyAutoCheck = 'update_auto_check';

  String _currentVersion = '';
  String _latestVersion = '';
  String _latestReleaseTag = '';
  String _downloadUrl = '';
  String _releaseNotes = '';
  bool _updateAvailable = false;
  bool _checking = false;
  String? _checkError;
  bool _downloading = false;
  bool _downloadComplete = false;
  double _downloadProgress = 0.0;
  bool _autoCheckEnabled = true;
  String? _pendingInstallerPath;
  String _selectedAssetName = '';

  String get currentVersion => _currentVersion;
  String get latestVersion => _latestVersion;
  String get releaseNotes => _releaseNotes;

  String get releaseUrl => _latestReleaseTag.isNotEmpty
      ? 'https://github.com/$_repoOwner/$_repoName/releases/tag/$_latestReleaseTag'
      : 'https://github.com/$_repoOwner/$_repoName/releases';
  bool get updateAvailable => _updateAvailable;
  bool get checking => _checking;

  String? get checkError => _checkError;
  bool get downloading => _downloading;
  bool get downloadComplete => _downloadComplete;
  double get downloadProgress => _downloadProgress;
  bool get autoCheckEnabled => _autoCheckEnabled;
  bool get hasPendingInstaller => _pendingInstallerPath != null;

  String get displayCurrentVersion => _formatVersionForDisplay(_currentVersion);
  String get displayLatestVersion => _formatVersionForDisplay(_latestVersion);

  String _formatVersionForDisplay(String v) {
    if (v.isEmpty) return v;
    final lower = v.toLowerCase();
    if (lower.startsWith('rawhide') || lower.startsWith('nightly')) {
      return v;
    }
    return 'v$v';
  }

  Future<void> Function()? _shutdownCallback;
  void setShutdownCallback(Future<void> Function() callback) {
    _shutdownCallback = callback;
  }

  @visibleForTesting
  static bool? debugIsSupportedOverride;

  @visibleForTesting
  static String? debugApiBaseOverride;

  static bool get isSupported {
    final override = debugIsSupportedOverride;
    if (override != null) return override;
    if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      return File('$exeDir\\.installed').existsSync();
    }
    if (Platform.isLinux) {
      return Platform.environment.containsKey('APPIMAGE');
    }
    if (Platform.isMacOS) {
      final exe = Platform.resolvedExecutable;
      return exe.contains('.app/Contents/MacOS/');
    }
    return false;
  }

  static String get _platformAsset {
    if (Platform.isWindows) {
      if (isNightlyBuild) return _windowsAssetNightly;
      return isPreRelease ? _windowsAssetBeta : _windowsAssetStable;
    }
    if (Platform.isLinux) {
      if (isNightlyBuild) return _linuxAssetNightly;
      return _linuxAsset;
    }
    if (Platform.isMacOS) {
      if (isNightlyBuild) return _macosAssetNightlyPkg;
      if (isPreRelease) return _macosAssetBetaPkg;
      return _macosAssetPkg;
    }
    return '';
  }

  Future<void> initialize() async {
    _currentVersion = appVersion;

    if (!isSupported) {
      notifyListeners();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    _autoCheckEnabled = prefs.getBool(_prefsKeyAutoCheck) ?? true;
    notifyListeners();
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    _autoCheckEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKeyAutoCheck, enabled);
    notifyListeners();
  }

  Future<bool> checkForUpdate() async {
    if (!isSupported || _checking) return false;

    _checking = true;
    _checkError = null;
    notifyListeners();

    final client = http.Client();
    final apiBase = debugApiBaseOverride ?? 'https://api.github.com';
    final wantPrerelease = isPreRelease;
    final releasePath = wantPrerelease
        ? 'releases?per_page=100'
        : 'releases/latest';
    try {
      // Stable checks fetch one release. Pre-releases still need the list to
      // find the most recently published release for their channel.
      final response = await client
          .get(
            Uri.parse('$apiBase/repos/$_repoOwner/$_repoName/$releasePath'),
            headers: {'Accept': 'application/vnd.github.v3+json'},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        debugPrint('Update check failed: ${response.statusCode}');
        _checkError = 'GitHub API: HTTP ${response.statusCode}';
        return false;
      }

      final decoded = jsonDecode(response.body);
      final List<dynamic> releases;
      if (wantPrerelease && decoded is List) {
        releases = decoded;
      } else if (!wantPrerelease &&
          decoded is Map<String, dynamic> &&
          decoded['tag_name'] is String &&
          (decoded['tag_name'] as String).isNotEmpty) {
        releases = [decoded];
      } else {
        debugPrint('Update check failed: unexpected response shape');
        _checkError = 'Unexpected response from GitHub';
        return false;
      }
      final targetRelease = selectTargetRelease(releases, wantPrerelease);
      if (targetRelease == null) return false;

      final originalTag = (targetRelease['tag_name'] as String? ?? '');
      final tagNameStripped = originalTag.replaceFirst(RegExp(r'^[vV]'), '');
      final normalizedVersion = _normalizeForCompare(tagNameStripped);
      final assets = targetRelease['assets'] as List<dynamic>? ?? [];

      final targetAsset = _platformAsset;
      String? installerUrl;
      String? resolvedAssetName;
      for (final asset in assets) {
        if (asset['name'] == targetAsset) {
          installerUrl = asset['browser_download_url'] as String?;
          resolvedAssetName = targetAsset;
          break;
        }
      }

      if (installerUrl == null) {
        debugPrint('No update asset ($targetAsset) found in release $originalTag');
        return false;
      }

      _latestReleaseTag = originalTag;
      _latestVersion = normalizedVersion;
      _downloadUrl = installerUrl;
      _selectedAssetName = resolvedAssetName ?? targetAsset;
      _releaseNotes = targetRelease['body'] as String? ?? '';
      _updateAvailable = _isNewerVersion(normalizedVersion, _currentVersion);

      return _updateAvailable;
    } catch (e) {
      debugPrint('Update check error: $e');
      _checkError = 'Could not check for updates';
      return false;
    } finally {
      client.close();
      _checking = false;
      notifyListeners();
    }
  }

  void notify() => notifyListeners();

  Future<void> downloadUpdate() => _downloadUpdateImpl();

  @visibleForTesting
  static String? validateInstallerDownload({required int receivedBytes, required int expectedBytes}) {
    if (expectedBytes > 0 && receivedBytes != expectedBytes) {
      return 'installer download truncated '
          '($receivedBytes of $expectedBytes bytes)';
    }
    if (receivedBytes < 1024 * 1024) {
      return 'installer download implausibly small ($receivedBytes bytes)';
    }
    return null;
  }

  Future<void> installNow() => _installNowImpl();

  Future<void> installOnClose() => _installOnCloseImpl();

  @visibleForTesting
  static Map<String, dynamic>? selectTargetRelease(List<dynamic> releases, bool wantPrerelease) {
    Map<String, dynamic>? best;
    DateTime? bestStamp;
    for (final release in releases) {
      if (release is! Map<String, dynamic>) continue;

      final tagLower = (release['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^[vV]'), '').toLowerCase();
      final isPrerelease = release['prerelease'] as bool? ?? false;
      final hasBetaString =
          tagLower.contains('beta') ||
          tagLower.contains('alpha') ||
          tagLower.contains('-rc') ||
          tagLower.contains('-dev') ||
          tagLower.contains('nightly') ||
          tagLower.contains('rawhide');
      final effectivelyBeta = isPrerelease || hasBetaString;
      if (wantPrerelease != effectivelyBeta) continue;

      final stamp = DateTime.tryParse((release['published_at'] ?? release['created_at'] ?? '') as String) ?? DateTime.fromMillisecondsSinceEpoch(0);
      if (best == null || stamp.isAfter(bestStamp!)) {
        best = release;
        bestStamp = stamp;
      }
    }
    return best;
  }

  String _normalizeForCompare(String v) {
    v = v.toLowerCase().replaceFirst(RegExp(r'^[vV]'), '');
    if (v.startsWith('nightly-')) {
      v = v.substring(8);
    }
    return v;
  }

  bool _isNewerVersion(String remote, String local) {
    final rClean = _normalizeForCompare(remote);
    final lClean = _normalizeForCompare(local);

    if (rClean == lClean) return false;

    if (rClean.startsWith('rawhide.') && lClean.startsWith('rawhide.')) {
      final rParts = rClean.split('.');
      final lParts = lClean.split('.');
      if (rParts.length >= 2 && lParts.length >= 2) {
        final rDate = int.tryParse(rParts[1]) ?? 0;
        final lDate = int.tryParse(lParts[1]) ?? 0;
        if (rDate > lDate) return true;
        if (rDate < lDate) return false;
        return true;
      }
    }

    final rSplit = rClean.split('-');
    final lSplit = lClean.split('-');

    final rBase = rSplit[0].split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lBase = lSplit[0].split('.').map((e) => int.tryParse(e) ?? 0).toList();

    while (rBase.length < lBase.length) {
      rBase.add(0);
    }
    while (lBase.length < rBase.length) {
      lBase.add(0);
    }

    for (int i = 0; i < rBase.length; i++) {
      if (rBase[i] > lBase[i]) return true;
      if (rBase[i] < lBase[i]) return false;
    }

    final rSuffix = rSplit.length > 1 ? rSplit[1] : '';
    final lSuffix = lSplit.length > 1 ? lSplit[1] : '';

    if (rSuffix.isEmpty && lSuffix.isNotEmpty) {
      return true; // Stable is newer than beta
    }
    if (rSuffix.isNotEmpty && lSuffix.isEmpty) {
      return false; // Beta is older than stable
    }

    return _compareAlphanumeric(rSuffix, lSuffix) > 0;
  }

  int _compareAlphanumeric(String a, String b) {
    final re = RegExp(r'(\d+)|(\D+)');
    final aMatches = re.allMatches(a).toList();
    final bMatches = re.allMatches(b).toList();

    for (int i = 0; i < min(aMatches.length, bMatches.length); i++) {
      final aVal = aMatches[i].group(0)!;
      final bVal = bMatches[i].group(0)!;

      final aNum = int.tryParse(aVal);
      final bNum = int.tryParse(bVal);

      if (aNum != null && bNum != null) {
        if (aNum != bNum) return aNum.compareTo(bNum);
      } else {
        if (aVal != bVal) return aVal.compareTo(bVal);
      }
    }
    return aMatches.length.compareTo(bMatches.length);
  }
}
