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

import 'package:front_porch_ai/models/lorebook_entry.dart';

int fnv1a32(String input) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(input)) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

int loreEntryHash(LorebookEntry e) => fnv1a32('${e.name}\x00${e.keys.join(',')}\x00${e.content}');

final RegExp _regexKeyShape = RegExp(r'^/(.+)/([gimsuy]*)$');

RegExp? tryParseRegexKey(String key) {
  final m = _regexKeyShape.firstMatch(key.trim());
  if (m == null) return null;
  return _compile(m.group(1)!, m.group(2)!);
}

RegExp? _compile(String pattern, String flags) {
  try {
    return RegExp(
      pattern,
      caseSensitive: !flags.contains('i'),
      multiLine: flags.contains('m'),
      dotAll: flags.contains('s'),
      unicode: flags.contains('u'),
    );
  } catch (_) {
    return null;
  }
}

bool keyMatchesText(
  String key,
  String text, {
  bool caseSensitive = false,
  bool? matchWholeWords,
  bool forceRegex = false,
}) {
  if (key.isEmpty) return false;

  final slashRegex = tryParseRegexKey(key);
  if (slashRegex != null) return slashRegex.hasMatch(text);

  if (forceRegex) {
    final bare = _compile(key, caseSensitive ? '' : 'i');
    if (bare != null) return bare.hasMatch(text);
  }

  final haystack = caseSensitive ? text : text.toLowerCase();
  final needle = caseSensitive ? key : key.toLowerCase();

  if (needle.contains('*')) {
    final escaped = RegExp.escape(needle).replaceAll(r'\*', '.*');
    return RegExp(escaped).hasMatch(haystack);
  }

  final wholeWords = matchWholeWords ?? true;
  if (!wholeWords || needle.contains(' ')) {
    return haystack.contains(needle);
  }
  return RegExp(r'(?:^|\W)' + RegExp.escape(needle) + r'(?:$|\W)').hasMatch(haystack);
}

bool secondaryLogicSatisfied(LorebookEntry entry, bool Function(String key) matches) {
  if (!entry.selective || entry.secondaryKeys.isEmpty) return true;
  switch (entry.selectiveLogic) {
    case SelectiveLogic.notAll:
      return !entry.secondaryKeys.every(matches);
    case SelectiveLogic.notAny:
      return !entry.secondaryKeys.any(matches);
    case SelectiveLogic.andAll:
      return entry.secondaryKeys.every(matches);
    case SelectiveLogic.andAny:
    default:
      return entry.secondaryKeys.any(matches);
  }
}
