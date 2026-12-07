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

export 'pockets/pockets.dart';

String? resolveRecipient(String to, List<String> names) {
  final t = to.trim().toLowerCase();
  if (t.isEmpty || names.isEmpty) return null;

  for (final n in names) {
    if (n.trim().toLowerCase() == t) return n;
  }

  final firsts = <String, List<String>>{};
  for (final n in names) {
    final f = n.trim().split(RegExp(r'\s+')).first.toLowerCase();
    if (f.isNotEmpty) (firsts[f] ??= []).add(n);
  }
  final hit = firsts[t];
  if (hit != null && hit.length == 1) return hit.single;

  return null;
}
