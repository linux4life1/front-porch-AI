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

class TtsReplayCache {
  File? _wav;
  String? _messageId;
  int? _textHash; // hash of sanitized text to detect edits
  String? _voice;
  String? _engine;
  double? _speed;

  String? get messageId => _messageId;

  File? hit({required String? messageId, required int textHash, required String voice, required String engine, required double speed}) {
    final wav = _wav;
    if (messageId != null &&
        messageId == _messageId &&
        textHash == _textHash &&
        voice == _voice &&
        engine == _engine &&
        speed == _speed &&
        wav != null &&
        wav.existsSync()) {
      return wav;
    }
    return null;
  }

  Future<void> store(File wav, {required String? messageId, required int textHash, required String voice, required String engine, required double speed}) async {
    final replaced = _wav;
    _wav = wav;
    _messageId = messageId;
    _textHash = textHash;
    _voice = voice;
    _engine = engine;
    _speed = speed;
    // All cast segments share a message ID but own different generated files.
    if (replaced != null && replaced.path != wav.path) {
      try {
        await replaced.delete();
      } on FileSystemException {
        // The engine may have removed its own temporary output.
      }
    }
  }

  void clear() {
    if (_wav != null) {
      try {
        _wav!.deleteSync();
      } catch (_) {
        /* no-op */
      }
      _wav = null;
    }
    _messageId = null;
    _textHash = null;
    _voice = null;
    _engine = null;
  }
}
