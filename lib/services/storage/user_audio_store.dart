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
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/audio_playback.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class UserAudioStore {
  const UserAudioStore._();

  static const int kUserAudioMaxBytes = 30 * 1024 * 1024;

  @visibleForTesting
  static Future<void> Function(String path)? testLoadOverride;

  @visibleForTesting
  static Future<List<({String name, int bytes, int modifiedMs})>> Function()? testListOverride;

  static Future<({String? name, String? error, String? note})> storeUserAudioPath(String path, StorageService storage) async {
    final name = p.basename(path);
    if (!name.toLowerCase().endsWith('.mp3')) {
      return (name: null, error: 'Only MP3 files are supported.', note: null);
    }
    final size = await File(path).length();
    if (size > kUserAudioMaxBytes) {
      return (
        name: null,
        error:
            'That sound file is larger than '
            '${kUserAudioMaxBytes ~/ (1024 * 1024)} MiB.',
        note: null,
      );
    }
    if (!_validMp3HeaderPath(path)) {
      return (name: null, error: 'That file is not a playable MP3.', note: null);
    }
    final dir = storage.audioDir;
    final bytes = await File(path).readAsBytes();
    final unique = _uniqueName(name, bytes);
    final dest = File(p.join(dir.path, unique));
    var wrote = false;
    try {
      await dir.create(recursive: true);
      if (p.equals(path, dest.path) || await dest.exists()) {
        return (name: unique, error: null, note: null);
      }
      await File(path).copy(dest.path);
      wrote = true;
    } catch (e) {
      return (name: null, error: 'Could not copy the file into your data folder ($e).', note: null);
    }
    final load = await _loadTest(dest.path);
    if (!load.ok) {
      try {
        if (wrote && await dest.exists()) await dest.delete();
      } catch (_) {
        /* no-op */
      }
      return (name: null, error: 'That file could not be loaded here.', note: null);
    }
    return (name: unique, error: null, note: load.note);
  }

  static Future<({String? name, String? error, String? note})> storeUserAudioBytes(Uint8List bytes, String fileName, StorageService storage) async {
    final name = _safeName(fileName);
    if (!name.toLowerCase().endsWith('.mp3')) {
      return (name: null, error: 'Only MP3 files are supported.', note: null);
    }
    if (bytes.length > kUserAudioMaxBytes) {
      return (
        name: null,
        error:
            'That sound file is larger than '
            '${kUserAudioMaxBytes ~/ (1024 * 1024)} MiB.',
        note: null,
      );
    }
    if (!_validMp3HeaderBytes(bytes)) {
      return (name: null, error: 'That file is not a playable MP3.', note: null);
    }
    final unique = _uniqueName(name, bytes);
    final dir = storage.audioDir;
    final dest = File(p.join(dir.path, unique));
    var wrote = false;
    try {
      await dir.create(recursive: true);
      if (!await dest.exists()) {
        await dest.writeAsBytes(bytes, flush: true);
        wrote = true;
      }
    } catch (e) {
      return (name: null, error: 'Could not write the file into your data folder ($e).', note: null);
    }
    if (wrote) {
      final load = await _loadTest(dest.path);
      if (!load.ok) {
        try {
          if (await dest.exists()) await dest.delete();
        } catch (_) {
          /* no-op */
        }
        return (name: null, error: 'That file could not be loaded here.', note: null);
      }
      return (name: unique, error: null, note: load.note);
    }
    return (name: unique, error: null, note: null);
  }

  static String _uniqueName(String name, Uint8List bytes) {
    final digest = sha256.convert(bytes).toString();
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '.mp3';
    return '$stem-${digest.substring(0, 6)}$ext';
  }

  static Future<List<({String name, int bytes, int modifiedMs})>> listUserAudio(StorageService storage) async {
    if (testListOverride != null) return testListOverride!();
    final dir = storage.audioDir;
    if (!await dir.exists()) return const [];
    final found = <({String name, int bytes, int modifiedMs})>[];
    await for (final entry in dir.list()) {
      if (entry is! File || !entry.path.toLowerCase().endsWith('.mp3')) {
        continue;
      }
      try {
        final stat = await entry.stat();
        found.add((name: p.basename(entry.path), bytes: stat.size, modifiedMs: stat.modified.millisecondsSinceEpoch));
      } catch (_) {
        /* no-op */
      }
    }
    found.sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
    return found;
  }

  static String _safeName(String fileName) => fileName.replaceAll(RegExp(r'[^A-Za-z0-9_.\-]'), '_').trim();

  static bool _validMp3HeaderBytes(Uint8List bytes) {
    if (bytes.length >= 3 && bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      return true;
    }
    return bytes.length >= 2 && bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0;
  }

  static bool _validMp3HeaderPath(String path) {
    try {
      final raf = File(path).openSync();
      try {
        final len = raf.lengthSync();
        final bytes = raf.readSync(len < 16 ? len : 16);
        return _validMp3HeaderBytes(bytes);
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<({bool ok, String? note})> _loadTest(String path) async {
    final hook = testLoadOverride;
    if (hook != null) {
      try {
        await hook(path);
        return (ok: true, note: null);
      } catch (_) {
        return (ok: false, note: null);
      }
    }
    if (!await AudioPlayback.available()) {
      return (
        ok: true,
        note:
            'Sound is off here: the header check passed but no player '
            'could load-test the file.',
      );
    }
    final old = AudioPlayer.preparationTimeout;
    AudioPlayer.preparationTimeout = const Duration(seconds: 10);
    try {
      final player = AudioPlayer();
      try {
        await player.setSourceDeviceFile(path);
        return (ok: true, note: null);
      } finally {
        await player.dispose();
      }
    } catch (_) {
      return (ok: false, note: null);
    } finally {
      AudioPlayer.preparationTimeout = old;
    }
  }
}
