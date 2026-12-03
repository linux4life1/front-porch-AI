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

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

const Set<String> kPostBleedGenSettingsKeys = {'output_sanitizer_enabled', 'output_sanitizer_rules'};

Future<int> healBledSessionGenOverrides(DatabaseConnectionUser db) async {
  final rows = await db
      .customSelect(
        'SELECT id, generation_settings FROM sessions '
        'WHERE generation_settings IS NOT NULL '
        "AND generation_settings != '' AND generation_settings != '{}'",
      )
      .get();

  int healed = 0;
  for (final row in rows) {
    final id = row.read<String>('id');
    final raw = row.read<String>('generation_settings');

    String cleaned;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        decoded.removeWhere((k, _) => !kPostBleedGenSettingsKeys.contains(k));
        cleaned = jsonEncode(decoded);
      } else {
        cleaned = '{}';
      }
    } catch (e) {
      debugPrint('[DB] v39 heal: unparseable gen settings on session $id: $e');
      cleaned = '{}';
    }

    if (cleaned == raw) continue;
    await db.customUpdate(
      'UPDATE sessions SET generation_settings = ? WHERE id = ?',
      variables: [Variable(cleaned), Variable(id)],
    );
    healed++;
  }
  return healed;
}
