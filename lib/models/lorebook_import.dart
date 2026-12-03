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

library;

import 'dart:convert';

import 'package:front_porch_ai/models/lorebook.dart';

Lorebook cloneLorebook(Lorebook source) => Lorebook(
  entries: [for (final e in source.entries) e.clone()],
  scanDepth: source.scanDepth,
  tokenBudget: source.tokenBudget,
  recursiveScanning: source.recursiveScanning,
  extensions: Map<String, dynamic>.from(source.extensions),
);

Lorebook? parseGroupLorebookJson(String raw) {
  if (raw.trim().isEmpty) return null;
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('not a lorebook object');
  }
  return Lorebook.fromJson(decoded);
}

String appendToGroupLorebookJson(String existingJson, List<LorebookEntry> incoming) {
  Lorebook book;
  if (existingJson.isEmpty) {
    book = Lorebook(entries: []);
  } else {
    try {
      book = Lorebook.fromJson(jsonDecode(existingJson) as Map<String, dynamic>);
    } catch (_) {
      book = Lorebook(entries: []);
    }
  }
  book.entries.addAll(incoming);
  return jsonEncode(book.toJson());
}
