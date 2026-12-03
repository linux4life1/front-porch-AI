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
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'backporch_api.dart';

class StoopAssetCache {
  StoopAssetCache({required this.dir, BackporchApi? api}) : _api = api ?? BackporchApi();

  static const maxConcurrent = 3;

  static StoopAssetCache? _shared;

  static StoopAssetCache shared(Directory dir) {
    final s = _shared;
    if (s != null && s.dir.path == dir.path) return s;
    return _shared = StoopAssetCache(dir: dir);
  }

  static Future<void> forgetAll() async {
    final s = _shared;
    if (s == null) return;
    if (await s.dir.exists()) await s.dir.delete(recursive: true);
  }

  final Directory dir;
  final BackporchApi _api;

  int _busy = 0;
  final _waiting = <Completer<void>>[];

  Future<Uint8List> bytes(String assetId, {required bool thumb, required String token}) async {
    final file = File(p.join(dir.path, _fileName(assetId, thumb)));
    if (await file.exists()) return file.readAsBytes();

    await _acquire();
    try {
      final data = await _api.assetBytes(token, assetId, thumb: thumb);
      await _store(file, data);
      return data;
    } finally {
      _release();
    }
  }

  Future<bool> has(String assetId, {required bool thumb}) => File(p.join(dir.path, _fileName(assetId, thumb))).exists();

  static String _fileName(String assetId, bool thumb) {
    final safe = assetId.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return '$safe.${thumb ? 't' : 'f'}';
  }

  Future<void> _store(File file, Uint8List data) async {
    await dir.create(recursive: true);
    final tmp = File('${file.path}.part');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(file.path);
  }

  Future<void> _acquire() async {
    if (_busy < maxConcurrent) {
      _busy++;
      return;
    }
    final slot = Completer<void>();
    _waiting.add(slot);
    await slot.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
      return;
    }
    _busy--;
  }
}
