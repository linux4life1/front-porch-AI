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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:front_porch_ai/services/atomic_prefs_store.dart';

class PrefsRecovery {
  PrefsRecovery._();

  static bool recovered = false;

  static DateTime? restoredFrom;

  static File? _file;
  static bool _locateFailed = false;

  static Future<File?> _settingsFile() async {
    if (SharedPreferencesStorePlatform.instance is! AtomicPrefsStore) {
      return null;
    }
    if (_file != null) return _file;
    if (_locateFailed || (!Platform.isWindows && !Platform.isLinux)) {
      return null;
    }
    try {
      final dir = await getApplicationSupportDirectory();
      return _file = File(p.join(dir.path, 'shared_preferences.json'));
    } catch (e) {
      _locateFailed = true;
      debugPrint('[Prefs] could not locate settings file: $e');
      return null;
    }
  }

  static Future<void> moveLegacyWindowsFolder({required bool nightly}) async {
    if (!Platform.isWindows) return;
    if (SharedPreferencesStorePlatform.instance is! AtomicPrefsStore) return;
    try {
      final appData = Platform.environment['APPDATA'];
      if (appData == null || appData.isEmpty) return;
      final legacy = Directory(p.join(appData, 'com.antigravity', 'Front Porch AI'));
      final current = await getApplicationSupportDirectory();
      if (p.equals(legacy.path, current.path) || !await legacy.exists()) {
        return;
      }
      final copied = await copyLegacyFiles(legacy, current);
      final merged = await mergeLegacySettingsFile(
        File(p.join(legacy.path, _prefsName)),
        File(p.join(current.path, _prefsName)),
        nightly: nightly,
      );
      debugPrint(
        '[Prefs] old Windows folder: $copied file(s) copied, '
        '${merged ? 'settings brought across' : 'settings already here'}',
      );
    } catch (e) {
      debugPrint('[Prefs] could not move the old settings folder: $e');
    }
  }

  static const String _prefsName = 'shared_preferences.json';

  static String _movedMarker(bool nightly) => 'flutter.${nightly ? 'beta_' : ''}moved_from_legacy_windows_folder';

  static Future<int> copyLegacyFiles(Directory from, Directory to) async {
    if (!await from.exists()) return 0;
    final marker = File(p.join(to.path, _filesMovedMarker));
    if (await marker.exists()) return 0;
    var copied = 0;
    await for (final entity in from.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: from.path);
      if (rel.startsWith(_prefsName)) continue;
      final target = File(p.join(to.path, rel));
      if (await target.exists()) continue;
      await target.parent.create(recursive: true);
      await entity.copy(target.path);
      copied++;
    }
    await to.create(recursive: true);
    await marker.writeAsString(DateTime.now().toUtc().toIso8601String());
    return copied;
  }

  static const String _filesMovedMarker = '.moved_from_com.antigravity';

  static Future<bool> mergeLegacySettingsFile(File legacy, File current, {required bool nightly}) async {
    if (!await legacy.exists()) return false;
    final old = jsonDecode(await legacy.readAsString());
    if (old is! Map) return false;
    var now = <String, Object?>{};
    if (await current.exists()) {
      final text = await current.readAsString();
      if (text.trim().isNotEmpty) {
        final decoded = jsonDecode(text);
        if (decoded is Map) now = decoded.cast<String, Object?>();
      }
    }
    final marker = _movedMarker(nightly);
    if (now[marker] == true) return false;
    if (await _goodCopyHas(current, marker)) return false;
    for (final e in old.entries) {
      final key = e.key;
      if (key is! String || !key.startsWith('flutter.')) continue;
      final beta = key.startsWith('flutter.beta_');
      if (beta == nightly) now[key] = e.value;
    }
    now[marker] = true;
    await current.parent.create(recursive: true);
    final tmp = File('${current.path}.move.tmp');
    await tmp.writeAsString(jsonEncode(now), flush: true);
    await tmp.rename(current.path);
    return true;
  }

  static Future<bool> _goodCopyHas(File current, String key) async {
    final good = File('${current.path}.good');
    try {
      if (!await good.exists()) return false;
      final decoded = jsonDecode(await good.readAsString());
      return decoded is Map && decoded[key] == true;
    } catch (e) {
      debugPrint('[Prefs] could not read the good settings copy: $e');
      return false;
    }
  }

  static Future<void> healIfCorrupt() async {
    await restoreBlankStore();
    final file = await _settingsFile();
    try {
      await SharedPreferences.getInstance();
      await snapshotGood();
      return;
    } on FormatException catch (e) {
      debugPrint('[Prefs] settings file is corrupt: $e');
    } catch (e) {
      debugPrint('[Prefs] settings probe failed (not corruption): $e');
      return;
    }

    if (file == null) return;
    if (!await moveCorruptFileAside(file)) return;
    final copyTime = await restoreGoodCopy(file);

    try {
      await SharedPreferences.getInstance();
      recovered = true;
      restoredFrom = copyTime;
      debugPrint(
        '[Prefs] recovered from corrupt settings; broken file kept at '
        '${file.path}.corrupt, '
        '${copyTime == null ? 'defaults in use' : 'restored copy from $copyTime'}',
      );
    } catch (e) {
      debugPrint('[Prefs] settings still unreadable after recovery: $e');
    }
  }

  static Future<void> restoreBlankStore() async {
    final file = await _settingsFile();
    if (file == null || !await isBlankStore(file)) return;
    final copyTime = await restoreGoodCopy(file);
    if (copyTime == null) return;
    recovered = true;
    restoredFrom = copyTime;
    debugPrint('[Prefs] settings file was blank; restored $copyTime copy');
  }

  static Future<void> snapshotGood() {
    return _snapshotting = _snapshotting.then((_) async {
      final file = await _settingsFile();
      if (file == null) return;
      await writeGoodCopy(file);
    });
  }

  static Future<void> _snapshotting = Future<void>.value();

  static Future<bool> writeGoodCopy(File file) async {
    try {
      if (!await file.exists()) return false;
      final text = await file.readAsString();
      if (!_isSettingsJson(text)) {
        debugPrint('[Prefs] settings file not parseable; good copy kept');
        return false;
      }
      final tmp = File('${file.path}.good.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename('${file.path}.good');
      return true;
    } catch (e) {
      debugPrint('[Prefs] could not refresh the good settings copy: $e');
      return false;
    }
  }

  static Future<DateTime?> restoreGoodCopy(File file) async {
    try {
      final good = File('${file.path}.good');
      if (!await good.exists()) return null;
      final text = await good.readAsString();
      if (!_isSettingsJson(text)) {
        debugPrint('[Prefs] good settings copy is unreadable too');
        return null;
      }
      final when = await good.lastModified();
      final tmp = File('${file.path}.restore.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(file.path);
      return when;
    } catch (e) {
      debugPrint('[Prefs] could not restore the good settings copy: $e');
      return null;
    }
  }

  static Future<bool> isBlankStore(File file) async {
    try {
      if (!await file.exists()) return true;
      if (await file.length() > 64) return false;
      return (await file.readAsString()).trim().isEmpty;
    } catch (e) {
      debugPrint('[Prefs] could not inspect the settings file: $e');
      return false;
    }
  }

  static bool _isSettingsJson(String text) {
    try {
      return jsonDecode(text) is Map;
    } on FormatException {
      return false;
    }
  }

  static Future<bool> moveCorruptFileAside(File file) async {
    try {
      if (!await file.exists()) return false;
      final backup = File('${file.path}.corrupt');
      if (await backup.exists()) await backup.delete();
      await file.rename(backup.path);
      return true;
    } catch (e) {
      debugPrint('[Prefs] could not move corrupt settings file aside: $e');
      return false;
    }
  }
}
