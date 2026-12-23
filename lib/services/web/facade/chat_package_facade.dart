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

import 'dart:typed_data';

import 'package:front_porch_ai/services/services.dart';

class ChatPackageMismatch implements Exception {
  ChatPackageMismatch(this.packageName, this.activeName);
  final String packageName;
  final String activeName;
}

class ChatPackageFacade {
  ChatPackageFacade(this._chat);
  final ChatService _chat;

  Future<Uint8List?> exportFpchat() => _chat.exportToFpchat();

  String? exportJsonl() => _chat.exportToSillyTavern();

  Future<String?> exportPlainText() =>
      _chat.exportChatPlainText(platformLabel: 'Web');

  Future<String?> exportHtml() => _chat.exportChatHtml(platformLabel: 'Web');

  Future<({bool fullRestore, String? warning})> importBytes(
    List<int> bytes, {
    String? mismatch,
  }) {
    final raw = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    return _chat.importChatPackage(
      raw,
      onCharacterMismatch: (pkg, active) async {
        if (mismatch == 'full') return true;
        if (mismatch == 'dialogue') return false;
        throw ChatPackageMismatch(pkg, active);
      },
    );
  }
}
